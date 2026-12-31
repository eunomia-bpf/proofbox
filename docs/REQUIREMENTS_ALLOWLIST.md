# Verbatim Requirements & Architectural Directions (Explicit Allowlist)

This document records the project sponsor's verbatim technical, architectural, verification-scope, benchmark, and repository-governance directives for `eunomia-bpf/verish` (and its planned `bash-lean` formalization split), governed by an **explicit allowlist**.

## Explicit Allowlist Policy

- **Allowlisted (included verbatim below)**: Every technical, architectural, verification-scope, real-trace benchmark, libc/OS-boundary, and repository-governance directive (`30` entries below), preserved word-for-word without paraphrasing.
- **Excluded from public Git by policy**: Operational chatter, internal development-tooling references, cluster/account administration, and unrelated topics. Where an entry mixed an operational clause with a core architectural directive (`V-069`), only the exact verbatim architectural clauses are included and marked `[clause-allowlisted]`.
- **Verification**: Every entry in this file is audited to contain zero internal development-tooling, credential, host, or personal-account identifiers.

## Allowlist Index

| Source ID | Timestamp (UTC) | Scope | Category |
| --- | --- | --- | --- |
| `V-029` | `2026-12-31T04:27:58Z` | `full-verbatim` | Origin: Verified Bash Semantics |
| `V-030` | `2026-12-31T04:28:29Z` | `full-verbatim` | Origin: Bash & Linux Syscalls |
| `V-032` | `2026-12-31T04:33:49Z` | `full-verbatim` | High-Impact End-to-End Demo |
| `V-033` | `2026-12-31T04:34:12Z` | `full-verbatim` | Lean 4 Policy Monitor & POSIX Parser |
| `V-037` | `2026-12-31T04:46:52Z` | `full-verbatim` | Zero-Sandbox Motivation |
| `V-038` | `2026-12-31T07:22:34Z` | `full-verbatim` | Zero-Sandbox Direction |
| `V-041` | `2026-12-31T07:27:33Z` | `full-verbatim` | Core Vision: Verified Bash, C Utilities & Python Semantics Without Sandbox |
| `V-042` | `2026-12-31T07:30:23Z` | `full-verbatim` | Start Report & Implementation |
| `V-043` | `2026-12-31T07:34:23Z` | `full-verbatim` | Project Naming Exploration |
| `V-045` | `2026-12-31T07:36:00Z` | `full-verbatim` | Terminology Accuracy (Not PCC) |
| `V-046` | `2026-12-31T07:36:59Z` | `full-verbatim` | Project Name (verish) & Killer Demo |
| `V-047` | `2026-12-31T07:39:17Z` | `full-verbatim` | Scope Boundaries (No ActPlane, Self-Written C Tools Only, Real Trace Benchmark, OSS Standards) |
| `V-048` | `2026-12-31T07:41:56Z` | `full-verbatim` | Non-Flat Layout & Mature OSS Governance + docs/ |
| `V-050` | `2026-12-31T12:10:42Z` | `full-verbatim` | Formal Spec Applications (Config & Memory Prediction) |
| `V-051` | `2026-12-31T12:13:34Z` | `full-verbatim` | Unique Capabilities of Complete Formal Specs in Lean |
| `V-052` | `2026-12-31T12:15:06Z` | `full-verbatim` | Simulator vs Formal Modeling Trade-Off |
| `V-055` | `2026-12-31T21:07:58Z` | `full-verbatim` | Frozen Story & Design Check |
| `V-056` | `2026-12-31T21:11:08Z` | `full-verbatim` | Beyond Strict Subsets |
| `V-057` | `2026-12-31T21:13:13Z` | `full-verbatim` | End-to-End Real Workload Traces |
| `V-058` | `2026-12-31T21:13:33Z` | `full-verbatim` | Immediate Real Trace Acquisition |
| `V-059` | `2026-12-31T21:21:49Z` | `full-verbatim` | Strict 2026 H2 Real Traces Only |
| `V-060` | `2026-12-31T21:22:00Z` | `full-verbatim` | Must Run End-to-End |
| `V-065` | `2026-12-31T21:55:39Z` | `full-verbatim` | Mandatory End-to-End Verification |
| `V-066` | `2026-12-31T22:04:25Z` | `full-verbatim` | Native Executor Boundary (exec.rs) |
| `V-067` | `2026-12-31T22:05:10Z` | `full-verbatim` | Verified Shell Semantics Scope |
| `V-068` | `2026-12-31T22:05:41Z` | `full-verbatim` | Questioning Artificial Sandbox/Env Restrictions |
| `V-069` | `2026-12-31T22:56:39Z` | `clause-allowlisted` | Core Generalization: Formally Verified Bash Language |
| `V-071` | `2026-12-31T22:58:21Z` | `full-verbatim` | Prove libc & OS Environment Boundaries Instead of Restricting Functionality |
| `V-072` | `2026-12-31T23:02:08Z` | `full-verbatim` | Repository Split: Complete Bash Lean Formalization (bash-lean) |
| `V-073` | `2026-12-31T23:05:06Z` | `full-verbatim` | Proceed Immediately |

---

## Verbatim Entries

### `V-029` — Origin: Verified Bash Semantics (`2026-12-31T04:27:58Z`)

```text
说起来有人对 bash 做过这样的吗
```

### `V-030` — Origin: Bash & Linux Syscalls (`2026-12-31T04:28:29Z`)

```text
bash 或者 linux 本身的 syscall 之类的?
```

### `V-032` — High-Impact End-to-End Demo (`2026-12-31T04:33:49Z`)

```text
那你觉得做一下能不能有一些很大的 impact 的端到端的 demo
```

### `V-033` — Lean 4 Policy Monitor & POSIX Parser (`2026-12-31T04:34:12Z`)

```text
Lean 4 沙箱策略监控（Tether 路线）+ 精简 POSIX 解析器无注入证明 反而正在起势 解释一下
```

### `V-037` — Zero-Sandbox Motivation (`2026-12-31T04:46:52Z`)

```text
在 Copy-on-Write 一次性沙箱里用 strace + 网络监控把真实副作用归约为 read/write/copy/uploadNet/downloadNet 还需要 sandbox?
```

### `V-038` — Zero-Sandbox Direction (`2026-12-31T07:22:34Z`)

```text
我觉得其实可以完全不需要
```

### `V-041` — Core Vision: Verified Bash, C Utilities & Python Semantics Without Sandbox (`2026-12-31T07:27:33Z`)

```text
因为我们还是不知道对应的用户态程序是怎么表达的，我想说的是对于 bash 和几个常用工具，包括 C 语言的语义做证明，也包括 Python。这样别人，比如说 agent 在提交一段 Python 代码的时候，我就可以知道这个应用能干嘛，一个 bash 的时候我也能知道这个应用能干嘛，那我他妈的就完全不需要 sandbox 了。
```

### `V-042` — Start Report & Implementation (`2026-12-31T07:30:23Z`)

```text
来开个 report，开始做，看看这个东西到底怎么做。
```

### `V-043` — Project Naming Exploration (`2026-12-31T07:34:23Z`)

```text
veribox? 搜索一下咋样?
```

### `V-045` — Terminology Accuracy (Not PCC) (`2026-12-31T07:36:00Z`)

```text
Proof-Carrying Execution 不对吧?和 PCC 没啥关系?
```

### `V-046` — Project Name (verish) & Killer Demo (`2026-12-31T07:36:59Z`)

```text
verish 你看看? 然后你看看 killer 的 demo 是啥?
```

### `V-047` — Scope Boundaries (No ActPlane, Self-Written C Tools Only, Real Trace Benchmark, OSS Standards) (`2026-12-31T07:39:17Z`)

```text
ActPlane 兜底黑盒 不考虑; klean 证 C 工具自己写的才考虑; demo 要做一个完整的 benchmark 并且回放不少真实 agent trace 对吧? 具体仓库怎么做? 以开源项目要求?
```

### `V-048` — Non-Flat Layout & Mature OSS Governance + docs/ (`2026-12-31T07:41:56Z`)

```text
不要平铺吧? 你看看整理一下, 也和 bpftime 等等成熟项目的治理模式对齐. 需要 docs 文档.
```

### `V-050` — Formal Spec Applications (Config & Memory Prediction) (`2026-12-31T12:10:42Z`)

```text
我有一个问题，假设给定配置和代码，给定一个执行轨迹的内存profiler 数据，给定软件完整的 spec，能不能算出配置变更之后的内存占用？还是别的方案更好？
```

### `V-051` — Unique Capabilities of Complete Formal Specs in Lean (`2026-12-31T12:13:34Z`)

```text
我说的是有完整的软件的形式化spec，比如lean，能做到啥原本不可能的事情或者很难的，说说？
```

### `V-052` — Simulator vs Formal Modeling Trade-Off (`2026-12-31T12:15:06Z`)

```text
我有一个问题，假设给定配置和代码，给定一个执行轨迹的内存profiler 数据，给定软件完整的 spec，能不能算出配置变更之后的内存占用？还是别的方案更好？这个是模拟器好还是形式化建模好？为啥？
```

### `V-055` — Frozen Story & Design Check (`2026-12-31T21:07:58Z`)

```text
story 和设计是不是冻结？做到啥了？
```

### `V-056` — Beyond Strict Subsets (`2026-12-31T21:11:08Z`)

```text
严格子集 Bash / Python 解析器（对 eval/exec/ctypes/dunder 等动态特性 fail-closed）、策略加载、Lean verish-check 桥接；不止吧？
```

### `V-057` — End-to-End Real Workload Traces (`2026-12-31T21:13:13Z`)

```text
是啊，我们端到端必须拿真实的许多 agent 轨迹
```

### `V-058` — Immediate Real Trace Acquisition (`2026-12-31T21:13:33Z`)

```text
现在就去找和下载
```

### `V-059` — Strict 2026 H2 Real Traces Only (`2026-12-31T21:21:49Z`)

```text
都要 2026 下半年的轨迹
```

### `V-060` — Must Run End-to-End (`2026-12-31T21:22:00Z`)

```text
必须确保跑通
```

### `V-065` — Mandatory End-to-End Verification (`2026-12-31T21:55:39Z`)

```text
必须端到端验证
```

### `V-066` — Native Executor Boundary (exec.rs) (`2026-12-31T22:04:25Z`)

```text
exec.rs 是啥
```

### `V-067` — Verified Shell Semantics Scope (`2026-12-31T22:05:10Z`)

```text
也就是等于我们在自己做 bash？
```

### `V-068` — Questioning Artificial Sandbox/Env Restrictions (`2026-12-31T22:05:41Z`)

```text
不放宽 openat2 + 空环境 + 固定路径安全边界 啥意思？搜索论文，没人做过类似的？
```

### `V-069` — Core Generalization: Formally Verified Bash Language (`2026-12-31T22:56:39Z`) *(clause-allowlisted)*

```text
你对旁边这个 Linux 的要求你也得记住，包括所有东西都要。我说得每句话都要有明确的记录。然后呢，我们核心是不是一个经过形式化验证的 bash 语言？这个东西是不是可以泛化，而不是只局限于这个，然后 agent 只是上面的一个用力。
```

### `V-071` — Prove libc & OS Environment Boundaries Instead of Restricting Functionality (`2026-12-31T22:58:21Z`)

```text
我觉得你前面说的不放宽、空环境、固定路径安全边界这些都不应该做。我们核心的话，你要加上对于 libc 语义和整个操作系统的一些边界的证明，然后在初始化环境的时候去检查一下环境是不是符合要求，而不是说完全跳过去限制你的功能。我们不应该限制功能，而且我们应该提供对于 bash 以及对于环境的一个完整的证明，才能做到我们想要的需求。
```

### `V-072` — Repository Split: Complete Bash Lean Formalization (bash-lean) (`2026-12-31T23:02:08Z`)

```text
我觉得你应该拆分成两个仓库，一个叫 bash-lean，我想说的是，我们是不是可以提供一个完整的 bash 的 lean 证明？
```

### `V-073` — Proceed Immediately (`2026-12-31T23:05:06Z`)

```text
对，那快去做。
```
