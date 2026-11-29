#!/usr/bin/env python3
"""Extract exact verified statistics from results.csv and experiment.py for figure rendering."""
import csv
import json
import random
from collections import Counter, defaultdict
from itertools import combinations
from pathlib import Path

OUT_DIR = Path(__file__).resolve().parent
ROOT = OUT_DIR.parent
EXP_DIR = ROOT / "experiments"
LEGACY_EXP_DIR = ROOT / "paper-source-and-experiments"
if not (EXP_DIR / "results.csv").is_file() and (LEGACY_EXP_DIR / "results.csv").is_file():
    EXP_DIR = LEGACY_EXP_DIR


def select_components(n, edges, pins):
    adjacent = [[] for _ in range(n)]
    for index, (u, v) in enumerate(edges):
        adjacent[u].append((v, index))
        adjacent[v].append((u, index))
    seen, selected = set(), set()
    for start in range(n):
        if start in seen or not adjacent[start]:
            continue
        stack, vertices, component = [start], {start}, set()
        seen.add(start)
        while stack:
            for neighbor, index in adjacent[stack.pop()]:
                component.add(index)
                if neighbor not in seen:
                    seen.add(neighbor)
                    vertices.add(neighbor)
                    stack.append(neighbor)
        if len(component) == len(vertices) - 1 and vertices.isdisjoint(pins):
            selected.update(component)
    return selected


def select_with_reuse(n, edges, pins, free):
    paid = [i for i in range(len(edges)) if i not in free]
    reduced = [edges[i] for i in paid]
    return set(free) | {paid[i] for i in select_components(n, reduced, pins)}


def gain(n, edges, pins, selected, free=frozenset()):
    live = set(pins)
    for index, endpoints in enumerate(edges):
        if index not in selected:
            live.update(endpoints)
    return n - len(live) - len(selected - free)


def select_locally(n, edges, pins, free):
    selected = set()
    while True:
        score = gain(n, edges, pins, selected, free)
        for i in range(len(edges)):
            if i not in selected and gain(n, edges, pins, selected | {i}, free) > score:
                selected.add(i)
                break
        else:
            return selected


def reconstruct_mixed_components():
    rng = random.Random(20261118)
    comp_map = {}
    for family in ("edge", "path", "star", "tree", "cycle", "pinned", "mixed"):
        for sample in range(24):
            n = 3 + sample % 10
            path = [(i - 1, i) for i in range(1, n)]
            tree = [(rng.randrange(i), i) for i in range(1, n)]
            if family == "edge":
                edges = [(2 * i, 2 * i + 1) for i in range(n)]
            else:
                edges = {
                    "path": path,
                    "star": [(0, i) for i in range(1, n)],
                    "tree": tree,
                    "cycle": path + [(0, n - 1)],
                    "pinned": tree,
                    "mixed": tree
                    + [
                        (n, n + 1),
                        (n + 1, n + 2),
                        (n, n + 2),
                        (n + 3, n + 4),
                        (n + 4, n + 5),
                    ],
                }[family]
                if family == "pinned":
                    rng.randrange(n)
            if family == "mixed":
                reused_idx = sample % len(edges)
                if reused_idx < n - 1:
                    comp = "tree"
                elif reused_idx < n + 2:
                    comp = "triangle"
                else:
                    comp = "pinned_path"
                comp_map[sample] = comp
    return comp_map


def main():
    rows = list(csv.DictReader((EXP_DIR / "results.csv").open(encoding="utf-8")))
    assert len(rows) == 240

    # 1. Summary & per-family savings (Figure 2)
    family_labels = [
        ("edge", "独立边"),
        ("path", "路径"),
        ("star", "星形"),
        ("tree", "随机树"),
        ("cycle", "环"),
        ("pinned", "带保留点的树"),
        ("mixed", "混合图"),
        ("reuse_cycle", "可复用的环"),
        ("reuse_pinned", "可复用的带保留点树"),
        ("reuse_mixed", "可复用的混合图"),
    ]
    families = []
    totals = Counter()
    for key, label in family_labels:
        fr = [r for r in rows if r["family"] == key]
        assert len(fr) == 24
        sums = {
            m: sum(int(r[m]) for r in fr)
            for m in ("input", "local", "instcombine", "o2", "batch", "batch_o2")
        }
        assert sums["batch"] == sums["batch_o2"]
        for m, v in sums.items():
            totals[m] += v
        families.append(
            {
                "key": key,
                "label": label,
                "reused": key.startswith("reuse_"),
                "counts": sums,
                "savings": {
                    "local": sums["input"] - sums["local"],
                    "instcombine": sums["input"] - sums["instcombine"],
                    "o2": sums["input"] - sums["o2"],
                    "batch": sums["input"] - sums["batch"],
                },
            }
        )

    # 2. Reuse per-sample gaps & mixed attribution (Figure 3)
    comp_map = reconstruct_mixed_components()
    reuse_matrix = {}
    for key in ("reuse_cycle", "reuse_pinned", "reuse_mixed"):
        fr = sorted(
            [r for r in rows if r["family"] == key], key=lambda r: int(r["sample"])
        )
        reuse_matrix[key] = [
            {
                "sample": int(r["sample"]),
                "n": 3 + int(r["sample"]) % 10,
                "local_gap": int(r["local"]) - int(r["batch"]),
                "ic_gap": int(r["instcombine"]) - int(r["batch"]),
                "o2_gap": int(r["o2"]) - int(r["batch"]),
                "comp": comp_map[int(r["sample"])] if key == "reuse_mixed" else key,
            }
            for r in fr
        ]

    mixed_attr = defaultdict(lambda: {"total": 0, "o2_missed": 0, "o2_matched": 0})
    for item in reuse_matrix["reuse_mixed"]:
        c = item["comp"]
        mixed_attr[c]["total"] += 1
        if item["o2_gap"] > 0:
            mixed_attr[c]["o2_missed"] += 1
        else:
            mixed_attr[c]["o2_matched"] += 1

    # 3. Scaling by n = 3..12 (Figure 4)
    scaling = {}
    for key in ("edge", "path", "reuse_cycle", "reuse_mixed", "cycle"):
        pts = []
        for n in range(3, 13):
            fr = [
                r
                for r in rows
                if r["family"] == key and (3 + int(r["sample"]) % 10) == n
            ]
            inp_avg = sum(int(r["input"]) for r in fr) / len(fr)
            o2_avg = sum(int(r["o2"]) for r in fr) / len(fr)
            bat_avg = sum(int(r["batch"]) for r in fr) / len(fr)
            ic_avg = sum(int(r["instcombine"]) for r in fr) / len(fr)
            pts.append(
                {
                    "n": n,
                    "input": inp_avg,
                    "o2": o2_avg,
                    "instcombine": ic_avg,
                    "batch": bat_avg,
                    "pct_batch": (inp_avg - bat_avg) / inp_avg * 100.0,
                    "pct_o2": (inp_avg - o2_avg) / inp_avg * 100.0,
                    "pct_o2_vs_batch": (o2_avg - bat_avg) / o2_avg * 100.0,
                }
            )
        scaling[key] = pts

    # 4. 4-vertex exhaustive oracle statistics (Figure 5)
    pairs = list(combinations(range(4), 2))
    opt_dist = {"no_reuse": Counter(), "reuse": Counter()}
    gap_dist = {"no_reuse": Counter(), "reuse": Counter()}
    counts_oracle = {"no_reuse": 0, "reuse": 0, "subsets_no_reuse": 0, "subsets_reuse": 0}
    for graph_mask in range(1 << len(pairs)):
        edges = [e for i, e in enumerate(pairs) if graph_mask >> i & 1]
        if set(sum(edges, ())) != set(range(4)):
            continue
        for pin_mask in range(16):
            pins = {i for i in range(4) if pin_mask >> i & 1}
            selections = [
                {i for i in range(len(edges)) if mask >> i & 1}
                for mask in range(1 << len(edges))
            ]
            for free in selections:
                best = max(gain(4, edges, pins, c, free) for c in selections)
                opt = gain(4, edges, pins, select_with_reuse(4, edges, pins, free), free)
                assert opt == best
                loc = gain(4, edges, pins, select_locally(4, edges, pins, free), free)
                k = "reuse" if free else "no_reuse"
                counts_oracle[k] += 1
                counts_oracle["subsets_" + k] += len(selections)
                opt_dist[k][opt] += 1
                gap_dist[k][opt - loc] += 1

    assert counts_oracle["no_reuse"] == 656
    assert counts_oracle["reuse"] == 9520

    payload = {
        "totals": dict(totals),
        "total_savings": {
            "local": totals["input"] - totals["local"],
            "instcombine": totals["input"] - totals["instcombine"],
            "o2": totals["input"] - totals["o2"],
            "batch": totals["input"] - totals["batch"],
        },
        "families": families,
        "reuse_matrix": reuse_matrix,
        "mixed_attribution": dict(mixed_attr),
        "scaling": scaling,
        "oracle": {
            "counts": counts_oracle,
            "opt_dist": {
                k: {str(d): int(opt_dist[k][d]) for d in range(5)}
                for k in ("no_reuse", "reuse")
            },
            "gap_dist": {
                k: {str(d): int(gap_dist[k][d]) for d in range(5)}
                for k in ("no_reuse", "reuse")
            },
        },
    }
    out_path = OUT_DIR / "chart_data.json"
    out_path.write_text(json.dumps(payload, indent=2, ensure_ascii=False), encoding="utf-8")
    print(f"Wrote {out_path} successfully.")
    print("Mixed attribution:", dict(mixed_attr))
    print("Total savings:", payload["total_savings"])


if __name__ == "__main__":
    main()
