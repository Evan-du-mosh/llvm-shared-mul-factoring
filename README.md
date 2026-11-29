# 基于图建模的共享乘法因式分解批量窥孔优化设计与实验分析

南方科技大学计算机科学与工程系（CS323 编译原理课程研究报告）

- **作者**：杜一凡（`12411328@mail.sustech.edu.cn`）、张颢严（`12412912@mail.sustech.edu.cn`）、段雨皓（`12411327@mail.sustech.edu.cn`）
- **单位**：南方科技大学计算机科学与工程系，深圳，中国

---

## 简介

本仓库包含论文《基于图建模的共享乘法因式分解批量窥孔优化设计与实验分析》的完整可复现实验代码、原始结果数据、LLVM IR 示例、图表绘制脚本以及 ACM 格式 LaTeX 源码与编译成品 PDF。

研究聚焦单个基本块内无溢出标志定宽标量整数运算的共享乘法因式分解（$kx_i + kx_j \to k(x_i + x_j)$）批量选择问题，以带保留点集 $P$ 与可复用边集 $F$ 的无向简单图刻画共享结构，给出了时间与空间复杂度均为 $O(|V|+|E|)$ 的全局最优 DFS 选择算法，并在四顶点全空间穷举（10,176 个实例）、五种位宽 Z3 位向量验证及 240 个合成 LLVM IR 函数上与 LLVM 22.1.0（独立 `InstCombine` 及关闭向量化的标量 `O2`）完成了系统对照与归因分析。

---

## 仓库目录结构

```text
.
├── paper/
│   ├── main.tex               # ACM 格式（acmart）论文 LaTeX 源码
│   ├── references.bib         # BibTeX 参考文献
│   ├── main.pdf               # 编译成品 PDF（13 页）
│   └── figures/               # 论文插图（图 2 至图 8 高分辨率 PNG）
├── experiments/
│   ├── experiment.py          # 核心算法、四顶点全空间穷举、Z3 位向量检查与 240 函数 LLVM 对照脚本
│   ├── results.csv            # 240 个合成 LLVM IR 函数的逐例静态算术指令统计
│   ├── validation.json        # 依赖版本、穷举核查计数与 Z3 五种位宽核验记录
│   ├── cycle-before.ll        # 论文清单 1：改写前三顶点环完整 LLVM IR（7 条算术指令）
│   └── cycle-after.ll         # 论文清单 2：改写后三顶点环完整 LLVM IR（6 条算术指令）
└── visualization/
    ├── extract_data.py        # 从 results.csv 与实验数据提取统计汇总脚本
    ├── chart_data.json        # 结构化图表统计数据
    └── render_figures.swift   # CoreGraphics 高分辨率学术图表渲染脚本（macOS）
```

---

## 快速复现实验

### 1. 环境依赖

实验记录采集于 `x86_64-pc-windows-msvc` 平台（Python 3.14），核心依赖版本如下：

```bash
python -m pip install llvmlite==0.50.0 z3-solver==5.4.1.0
```

> 说明：`llvmlite 0.50.0` 内置 **LLVM 22.1.0**，`z3-solver 5.4.1` 用于位向量代数等价性验证。

### 2. 运行全部实验

```bash
cd experiments
python experiment.py
```

脚本将使用固定随机种子 `20261118` 重新执行以下全部验证与对照测量，并重建 `results.csv` 与 `validation.json`：

1. **四顶点无孤立点全空间穷举检验**：41 个简单图、10,176 个实例（242,432 次子集求值），算法输出与穷举最优值失效率为 `0.00%`；
2. **Z3 位向量代数等价性验证**：在 1、8、16、32、64 位位宽上核验 $(ak + bk) - (a + b)k \equiv 0 \pmod{2^w}$，全部返回 `unsat`；
3. **240 个合成 LLVM IR 函数对照**：覆盖 10 类图拓扑（7 类无复用共 168 例、3 类含复用共 72 例），统计输入、严格局部法、本文批量法、独立 `InstCombine`、关闭向量化的标量 `O2` 与批量后 `O2` 的静态 `add`/`mul` 指令总数，全部模块均通过 `module.verify()` 校验。

---

## 复现表 1 的严格局部法统计

在仓库根目录运行以下命令。脚本读取 `experiments/results.csv` 并重新穷举四顶点实例，将结果写入 `visualization/chart_data.json`。

```bash
python3 visualization/extract_data.py
```

`oracle.gap_dist` 按严格局部法与最优解的指令数差距统计实例。将正差距各项相加，无复用组有 16 个未达最优实例，含复用组有 3,313 个。

---

## 编译论文 PDF

进入 `paper/` 目录后，推荐使用 [Tectonic](https://tectonic-typesetting.github.io/) 自动完成 XeTeX 与 BibTeX 编译：

```bash
cd paper
tectonic main.tex
```

或使用 TeX Live（需安装 `acmart` 与 `xeCJK`）：

```bash
cd paper
xelatex main
bibtex main
xelatex main
xelatex main
```

---

## AI 工具使用与作者责任声明

本研究由署名作者主导完成核心设计、验证与分析，在数学建模与证明梳理、实验脚本编写、图表绘制及行文与 LaTeX 排版等环节部分使用了生成式 AI 工具辅助生成（详见论文第 4 节说明）。依据 ACM 作者署名政策，AI 工具不具备作者资格，本仓库及论文的全部推导过程、实验复现核验与最终结论均由署名作者审核确认并承担全部责任。
