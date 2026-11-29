"""Reproduce the graph, bit-vector, and LLVM experiments in the paper."""
import csv
from itertools import chain, combinations
import json
from pathlib import Path
import random
import re

import llvmlite
from llvmlite import binding as llvm
import z3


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


def gain(n, edges, pins, selected, free=frozenset()):
    live = set(pins)
    for index, endpoints in enumerate(edges):
        if index not in selected:
            live.update(endpoints)
    return n - len(live) - len(selected - free)


def check_oracle():
    pairs = list(combinations(range(4), 2))
    cases, subsets, reuse_cases, reuse_subsets = 0, 0, 0, 0
    for graph_mask in range(1 << len(pairs)):
        edges = [e for i, e in enumerate(pairs) if graph_mask >> i & 1]
        if set(sum(edges, ())) != set(range(4)):
            continue
        for pin_mask in range(16):
            pins = {i for i in range(4) if pin_mask >> i & 1}
            selections = [{i for i in range(len(edges)) if mask >> i & 1}
                          for mask in range(1 << len(edges))]
            for free in selections:
                best = max(gain(4, edges, pins, chosen, free) for chosen in selections)
                assert gain(4, edges, pins, select_with_reuse(4, edges, pins, free), free) == best
                if free:
                    reuse_cases += 1
                    reuse_subsets += len(selections)
                else:
                    cases += 1
                    subsets += len(selections)
    return cases, subsets, reuse_cases, reuse_subsets


def check_bitvectors():
    answers = {}
    for width in (1, 8, 16, 32, 64):
        a, b, k = z3.BitVecs("a b k", width)
        solver = z3.Solver()
        solver.set(timeout=10000)
        solver.add(z3.simplify(a * k + b * k - (a + b) * k, som=True) != 0)
        result = solver.check()
        assert result == z3.unsat
        answers[width] = str(result)
    return answers


def corpus():
    rng = random.Random(20261118)
    for family in ("edge", "path", "star", "tree", "cycle", "pinned", "mixed"):
        for sample in range(24):
            n = 3 + sample % 10
            path = [(i - 1, i) for i in range(1, n)]
            tree = [(rng.randrange(i), i) for i in range(1, n)]
            pins = set()
            if family == "edge":
                size = 2 * n
                edges = [(2 * i, 2 * i + 1) for i in range(n)]
            else:
                size = n
                edges = {
                    "path": path,
                    "star": [(0, i) for i in range(1, n)],
                    "tree": tree,
                    "cycle": path + [(0, n - 1)],
                    "pinned": tree,
                    "mixed": tree + [(n, n + 1), (n + 1, n + 2), (n, n + 2),
                                     (n + 3, n + 4), (n + 4, n + 5)],
                }[family]
                if family == "pinned":
                    pins.add(rng.randrange(n))
                if family == "mixed":
                    size += 6
                    pins.add(n + 3)
            yield family, sample, size, edges, pins


def emit_ir(n, edges, pins, selected, free=frozenset()):
    needed = set(pins)
    for index, (u, v) in enumerate(edges):
        if index not in selected:
            needed.update((u, v))
    args = ", ".join(f"i32 noundef %x{i}" for i in range(n))
    lines = [
        f'define void @kernel(ptr %out, i32 noundef %k, {args}) {{',
        'entry:',
    ]
    for i in sorted(needed):
        lines.append(f"  %m{i} = mul i32 %k, %x{i}")
    for index, (u, v) in enumerate(edges):
        if index in free or index in selected:
            lines.append(f"  %a{index} = add i32 %x{u}, %x{v}")
        if index in selected:
            lines.append(f"  %r{index} = mul i32 %k, %a{index}")
        else:
            lines.append(f"  %r{index} = add i32 %m{u}, %m{v}")
    outputs = [f"%r{i}" for i in range(len(edges))]
    outputs.extend(f"%m{i}" for i in sorted(pins))
    outputs.extend(f"%a{i}" for i in sorted(free))
    for i, value in enumerate(outputs):
        lines.extend((f"  %p{i} = getelementptr i32, ptr %out, i64 {i}",
                      f"  store i32 {value}, ptr %p{i}, align 4"))
    return "\n".join(lines + ["  ret void", "}"])


def arithmetic(module):
    return sum(bool(re.search(r"= (?:add|mul)\b", str(insn)))
               for block in module.get_function("kernel").blocks
               for insn in block.instructions)


def optimize(ir, target, options, instcombine=False):
    with llvm.create_pass_builder(target, options) as builder:
        if instcombine:
            manager = llvm.create_new_module_pass_manager()
            manager.add_instruction_combine_pass()
        else:
            manager = builder.getModulePassManager()
        with manager, llvm.parse_assembly(ir) as module:
            module.verify()
            manager.run(module, builder)
            module.verify()
            return arithmetic(module)


def run():
    llvm.initialize_native_target()
    llvm.initialize_native_asmprinter()
    target = llvm.Target.from_default_triple().create_target_machine()
    results = []
    with llvm.create_pipeline_tuning_options(speed_level=2) as options:
        options.loop_vectorization = False
        options.slp_vectorization = False
        instances = list(corpus())
        reuse = {"cycle": "reuse_cycle", "pinned": "reuse_pinned", "mixed": "reuse_mixed"}
        augmented = [(reuse[f], s, n, e, p, {s % len(e)})
                     for f, s, n, e, p in instances if f in reuse]
        base = ((f, s, n, e, p, set()) for f, s, n, e, p in instances)
        for family, sample, n, edges, pins, free in chain(base, augmented):
            selected = select_with_reuse(n, edges, pins, free)
            local = select_locally(n, edges, pins, free)
            original = emit_ir(n, edges, pins, set(), free)
            rewritten = emit_ir(n, edges, pins, selected, free)
            with llvm.parse_assembly(original) as before, llvm.parse_assembly(rewritten) as after:
                before.verify()
                after.verify()
                baseline, batch = arithmetic(before), arithmetic(after)
            assert baseline - batch == gain(n, edges, pins, selected, free)
            results.append(dict(
                family=family, sample=sample, vertices=n, edges=len(edges),
                pins=len(pins), reused=len(free), input=baseline,
                local=baseline - gain(n, edges, pins, local, free), batch=batch,
                instcombine=optimize(original, target, options, True),
                o2=optimize(original, target, options),
                batch_o2=optimize(rewritten, target, options),
            ))
    oracle_cases, oracle_subsets, reuse_cases, reuse_subsets = check_oracle()
    summary = dict(llvmlite=llvmlite.__version__, llvm=llvm.llvm_version_info,
                   target=llvm.get_default_triple(), z3=z3.get_version_string(),
                   oracle_cases=oracle_cases, oracle_subsets=oracle_subsets,
                   reuse_cases=reuse_cases, reuse_subsets=reuse_subsets,
                   bitvectors=check_bitvectors())
    with Path("results.csv").open("w", newline="", encoding="utf-8") as handle:
        writer = csv.DictWriter(handle, fieldnames=list(results[0]))
        writer.writeheader()
        writer.writerows(results)
    Path("validation.json").write_text(json.dumps(summary, indent=2) + "\n", encoding="utf-8")
    print(json.dumps(summary))
    keys = ("input", "local", "batch", "instcombine", "o2", "batch_o2")
    print("family", *keys)
    for family in dict.fromkeys(row["family"] for row in results):
        print(family, *(sum(row[key] for row in results if row["family"] == family)
                        for key in keys))
    print("total", *(sum(row[key] for row in results) for key in keys))


if __name__ == "__main__":
    run()
