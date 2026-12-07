#!/usr/bin/env python3

# SPDX-FileCopyrightText: Copyright (C) 2021-2026 Software Radio Systems Limited
# SPDX-License-Identifier: BSD-3-Clause-Open-MPI

"""Render every values example in docs/*.md and charts/*/README.md with `helm template`.

An example is a fenced ```yaml block that carries a header comment naming its chart:

    # chart: ocudu-cu-cp
    # with: values-o1.yaml
    o1:
      enable_ocudu_o1: true

`# chart:` names the chart under charts/ that the example is rendered against. Text after
the names ("# chart: ocudu-cu — ipsec default", "# chart: ocudu-du   (DPDK mode)") is a
note and is ignored. Several charts may be listed ("ocudu-cu, ocudu-cu-cp or ocudu-cu-up"),
and the example is rendered once against each. A block may hold several `# chart:` lines;
each one starts a new example that runs to the next `# chart:` line or the end of the block.

Every ```yaml block must start with a `# chart:` line (blank lines above it are fine), so
that a new example cannot be skipped by forgetting the header. A block that is not a Helm
values example (a Kubernetes manifest, an application config, a ConfigMap) opts out with
`# chart: none`.

`# with:` (optional, right below `# chart:`) lists values files, relative to the chart's
directory, that the example is layered on top of: `helm template` gets them as `-f` in
order, then the example itself.

Charts with remote dependencies (grafana-ocudu) must have them fetched first
(`helm dependency update`); the CI job does this before running the check.

The check fails when an example does not render, names a chart or a `# with:` file that
does not exist, when a `# with:` line is not directly below `# chart:`, or when no example is found at all (so a changed convention cannot make it
pass by checking nothing).
"""

import argparse
import re
import subprocess
import sys
import tempfile
import textwrap
from dataclasses import dataclass, field
from pathlib import Path

FENCE_OPEN = re.compile(r"^(?P<indent>\s*)```\s*(?:ya?ml)\s*$")
FENCE_CLOSE = re.compile(r"^\s*```\s*$")
CHART_LINE = re.compile(r"^\s*#\s*chart:\s*(?P<rest>.*?)\s*$")
WITH_LINE = re.compile(r"^\s*#\s*with:\s*(?P<rest>.*?)\s*$")
NO_CHART = "none"  # `# chart: none` opts a block out: it is not a Helm values example
CHART_NAME = re.compile(r"^[A-Za-z0-9][A-Za-z0-9_-]*$")


@dataclass
class Example:
    doc: Path
    line: int  # 1-based line of the `# chart:` header
    charts: list[str]
    with_files: list[str] = field(default_factory=list)
    body: str = ""
    body_line: int = 1  # 1-based doc line where `body` starts
    errors: list[str] = field(default_factory=list)


def parse_chart_names(rest: str) -> list[str]:
    """Pull the chart names out of the text after `# chart:`, dropping any trailing note."""
    names_part = re.split(r"\s+[—–-]{1,2}\s+|\s{2,}|\s+\(", rest, maxsplit=1)[0]
    return [n for n in re.split(r"\s*,\s*|\s+or\s+|\s+", names_part) if n and n != "or"]


def block_examples(doc: Path, start: int, lines: list[str]) -> list[Example]:
    """Split one fenced block (already dedented) into its examples."""
    first = next((i for i, text in enumerate(lines) if text.strip()), None)
    if first is None:
        return []
    if not CHART_LINE.match(lines[first]):
        # Anything above the first `# chart:` (a `# with:`, a comment, values) would be
        # skipped silently, so a block without a header would never be rendered.
        where = f"{doc}:{start + first}"
        return [
            Example(
                doc=doc,
                line=start + first,
                charts=[],
                errors=[
                    f"{where}: a yaml block must start with '# chart: <chart>', or with "
                    f"'# chart: {NO_CHART}' if it is not a Helm values example"
                ],
            )
        ]
    heads = [i for i, text in enumerate(lines) if CHART_LINE.match(text)]
    examples = []
    for n, head in enumerate(heads):
        end = heads[n + 1] if n + 1 < len(heads) else len(lines)
        ex = Example(
            doc=doc,
            line=start + head,
            charts=parse_chart_names(CHART_LINE.match(lines[head]).group("rest")),
        )
        i = head + 1
        while i < end and (m := WITH_LINE.match(lines[i])):
            ex.with_files += [f for f in re.split(r"[\s,]+", m.group("rest")) if f]
            i += 1
        ex.body = textwrap.dedent("\n".join(lines[i:end])) + "\n"
        ex.body_line = start + i
        for j in range(i, end):
            if WITH_LINE.match(lines[j]):
                ex.errors.append(
                    f"{doc}:{start + j}: '# with:' must sit directly below '# chart:'; "
                    "anywhere else it is only a YAML comment and the file is not applied"
                )
        examples.append(ex)
    return examples


def find_examples(doc: Path) -> list[Example]:
    lines = doc.read_text(encoding="utf-8").splitlines()
    examples = []
    i = 0
    while i < len(lines):
        opened = FENCE_OPEN.match(lines[i])
        if not opened:
            i += 1
            continue
        first = i + 2  # 1-based line number of the first line inside the fence
        i += 1
        block = []
        while i < len(lines) and not FENCE_CLOSE.match(lines[i]):
            block.append(lines[i])
            i += 1
        i += 1
        indent = len(opened.group("indent"))
        block = [text[indent:] if text[:indent].isspace() else text for text in block]
        examples += block_examples(doc, first, block)
    return examples


def render(ex: Example, chart: str, charts_dir: Path, helm: str) -> str | None:
    """Render one example against one chart. Return an error message, or None on success."""
    chart_dir = charts_dir / chart
    if not CHART_NAME.match(chart) or not (chart_dir / "Chart.yaml").is_file():
        return f"chart '{chart}' does not exist (no {chart_dir}/Chart.yaml)"
    cmd = [helm, "template", "docs-example", str(chart_dir)]
    for name in ex.with_files:
        path = chart_dir / name
        if not path.is_file():
            return f"'# with: {name}' does not exist (no {path})"
        cmd += ["-f", str(path)]
    with tempfile.TemporaryDirectory() as tmp:
        values = Path(tmp) / "example-values.yaml"
        # Pad so the body starts on its doc line: helm's "line N" is then the doc line.
        values.write_text("\n" * (ex.body_line - 1) + ex.body, encoding="utf-8")
        result = subprocess.run(cmd + ["-f", str(values)], capture_output=True, text=True)
    if result.returncode != 0:
        # Name the doc, not the temporary file the example was written to.
        message = result.stderr.strip().replace(str(values), str(ex.doc))
        return f"helm template failed:\n{textwrap.indent(message, '    ')}"
    return None


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    parser.add_argument("--docs", type=Path, default=Path("docs"), help="directory of guides")
    parser.add_argument(
        "--readmes", type=Path, nargs="*", default=None,
        help="chart READMEs to check too (default: <charts>/*/README.md)",
    )
    parser.add_argument("--charts", type=Path, default=Path("charts"), help="directory of charts")
    parser.add_argument("--helm", default="helm", help="helm binary")
    args = parser.parse_args()

    readmes = args.readmes if args.readmes is not None else sorted(args.charts.glob("*/README.md"))
    docs = sorted(args.docs.glob("*.md")) + list(readmes)
    examples = [ex for doc in docs for ex in find_examples(doc)]
    if not examples:
        print(f"error: no '# chart:' examples found in {args.docs}/*.md or chart READMEs", file=sys.stderr)
        return 1

    failed = 0
    rendered = 0
    skipped = 0
    for ex in examples:
        where = f"{ex.doc}:{ex.line}"
        if ex.errors:
            for err in ex.errors:
                print(f"FAIL {err}")
                failed += 1
            continue
        if not ex.charts:
            print(f"FAIL {where}: '# chart:' names no chart")
            failed += 1
            continue
        if NO_CHART in ex.charts:
            if ex.charts != [NO_CHART]:
                print(f"FAIL {where}: '# chart: {NO_CHART}' cannot be combined with a chart name")
                failed += 1
            else:
                print(f"skip {where}: '# chart: {NO_CHART}'")
                skipped += 1
            continue
        for chart in ex.charts:
            error = render(ex, chart, args.charts, args.helm)
            if error:
                print(f"FAIL {where} [{chart}]: {error}")
                failed += 1
            else:
                print(f"ok   {where} [{chart}]")
                rendered += 1

    print(
        f"\n{len(examples)} examples, {rendered + failed} renders "
        f"(an example naming several charts renders once per chart): "
        f"{rendered} passed, {failed} failed, {skipped} examples skipped ('# chart: {NO_CHART}')"
    )
    if failed:
        print(
            f"""
Every values example in {args.docs}/*.md and charts/*/README.md that starts with a '# chart: <chart>' comment is
rendered with 'helm template' against charts/<chart>/, so the docs cannot drift from the
charts. An example failed because it no longer renders against its chart, or it names a
chart or '# with:' file that does not exist. Either fix the example in the doc, or, if the
chart change was intended, update the example to match it.

Convention: see the docstring of .gitlab/ci/checkers/check_docs_examples.py"""
        )
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
