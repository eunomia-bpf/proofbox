# Verbatim Requirements & Architectural Directions (Explicit Allowlist)

This document records the project sponsor's verbatim technical, architectural, verification-scope, benchmark, and repository-governance directives for `eunomia-bpf/proofbox` and `eunomia-bpf/bash-lean`, generated deterministically by script from the conversation transcript under an **explicit allowlist**.

## Explicit Allowlist Policy

- **Allowlisted (generated directly from conversation history, `47` entries below)**: Every entry is extracted verbatim by script and byte-checked against the source transcript with zero paraphrasing.
- **Excluded from public Git by policy**: Operational chatter, internal development-tooling references, cluster/account administration, and unrelated topics. Where a message mixes an operational clause with a core technical directive, only the exact verbatim technical clauses are included (`clause-allowlisted`).
- **Automated verification**: Every entry is machine-checked to be a literal substring of the original human request and free of internal tooling, host, credential, or personal-account identifiers.

## Allowlist Index

| Source ID | Timestamp (UTC) | Source Hash | Scope | Category |
| --- | --- | --- | --- | --- |
| `V-029` | `2026-12-31T04:27:58Z` | `8b18bbac813b16c9` | `full-verbatim` | Origin: Verified Bash Semantics |
| `V-030` | `2026-12-31T04:28:29Z` | `9015a45bf62af415` | `full-verbatim` | Origin: Bash & Linux Syscalls |
| `V-032` | `2026-12-31T04:33:49Z` | `543c4deaad7df125` | `full-verbatim` | High-Impact End-to-End Demo |
| `V-033` | `2026-12-31T04:34:12Z` | `de9ec9baa001c0fb` | `full-verbatim` | Lean 4 Policy Monitor & POSIX Parser |
| `V-037` | `2026-12-31T04:46:52Z` | `e303ae902b5f2c5d` | `full-verbatim` | Zero-Sandbox Motivation |
| `V-038` | `2026-12-31T07:22:34Z` | `43f0a96978e667eb` | `full-verbatim` | Zero-Sandbox Direction |
| `V-041` | `2026-12-31T07:27:33Z` | `18da2fefd2ea4251` | `full-verbatim` | Core Vision: Verified Bash, C Utilities & Python Semantics Without Sandbox |
| `V-042` | `2026-12-31T07:30:23Z` | `59aeb9714820ebca` | `full-verbatim` | Start Report & Implementation |
| `V-043` | `2026-12-31T07:34:23Z` | `245f88d237f2a851` | `full-verbatim` | Project Naming Exploration |
| `V-045` | `2026-12-31T07:36:00Z` | `6250c5442d05c177` | `full-verbatim` | Terminology Accuracy (Not PCC) |
| `V-046` | `2026-12-31T07:36:59Z` | `0453685ba72dea89` | `full-verbatim` | Initial Naming & Killer Demo |
| `V-047` | `2026-12-31T07:39:17Z` | `d21317871fbb0521` | `full-verbatim` | Scope Boundaries (No ActPlane, Self-Written C Tools Only, Real Trace Benchmark, OSS Standards) |
| `V-048` | `2026-12-31T07:41:56Z` | `18e5c24450f06a78` | `full-verbatim` | Non-Flat Layout & Mature OSS Governance + docs/ |
| `V-050` | `2026-12-31T12:10:42Z` | `10112210cbd05f68` | `full-verbatim` | Formal Spec Applications (Config & Memory Prediction) |
| `V-051` | `2026-12-31T12:13:34Z` | `a2bb5b9c3d8e6904` | `full-verbatim` | Unique Capabilities of Complete Formal Specs in Lean |
| `V-052` | `2026-12-31T12:15:06Z` | `e3b00df87d857337` | `full-verbatim` | Simulator vs Formal Modeling Trade-Off |
| `V-055` | `2026-12-31T21:07:58Z` | `433df54c96b009eb` | `full-verbatim` | Frozen Story & Design Check |
| `V-056` | `2026-12-31T21:11:08Z` | `20b07bd35526b6d7` | `full-verbatim` | Beyond Strict Subsets |
| `V-057` | `2026-12-31T21:13:13Z` | `0804964b98998ee6` | `full-verbatim` | End-to-End Real Workload Traces |
| `V-058` | `2026-12-31T21:13:33Z` | `77bbb4a7515c70de` | `full-verbatim` | Immediate Real Trace Acquisition |
| `V-059` | `2026-12-31T21:21:49Z` | `08c06289da0f0fa1` | `full-verbatim` | Strict 2026 H2 Real Traces Only |
| `V-060` | `2026-12-31T21:22:00Z` | `bb7438ec9f7c9517` | `full-verbatim` | Must Run End-to-End |
| `V-065` | `2026-12-31T21:55:39Z` | `b6a834383e0bd557` | `full-verbatim` | Mandatory End-to-End Verification |
| `V-066` | `2026-12-31T22:04:25Z` | `888623bfc6defde6` | `full-verbatim` | Native Executor Boundary (exec.rs) |
| `V-067` | `2026-12-31T22:05:10Z` | `2a54bfeab8a4e349` | `full-verbatim` | Verified Shell Semantics Scope |
| `V-068` | `2026-12-31T22:05:41Z` | `4b21bad91b31df82` | `full-verbatim` | Questioning Artificial Sandbox/Env Restrictions |
| `V-069` | `2026-12-31T22:56:39Z` | `7088c559b51b77a9` | `clause-allowlisted` | Core Generalization: Formally Verified Bash Language |
| `V-071` | `2026-12-31T22:58:21Z` | `47f32d9076b02ed9` | `full-verbatim` | Prove libc & OS Environment Boundaries Instead of Restricting Functionality |
| `V-072` | `2026-12-31T23:02:08Z` | `a4e9fa5f339ed5cd` | `full-verbatim` | Repository Split: Complete Bash Lean Formalization (bash-lean) |
| `V-073` | `2026-12-31T23:05:06Z` | `6dd30cca6b6a4d92` | `full-verbatim` | Proceed Immediately |
| `V-075` | `2026-12-31T23:42:33Z` | `7511ecb215cb2133` | `full-verbatim` | Upper Framework Rename Candidate (proofbox) |
| `V-076` | `2026-12-31T23:42:41Z` | `e85bd532f9fd287c` | `full-verbatim` | Keep Semantics Library Name (bash-lean) |
| `V-077` | `2026-12-31T23:47:18Z` | `75a28e16be36d91c` | `full-verbatim` | Confirm Upper Framework Rename (proofbox) |
| `V-078` | `2027-01-01T00:35:47Z` | `d786397ddeef0e5b` | `full-verbatim` | Rebuild Directory Names & Reorganize Layout |
| `V-080` | `2027-01-01T01:04:01Z` | `e43906d78f1160a8` | `full-verbatim` | Anti-Ad-Hoc Discipline & Periodic Drift Audit |
| `V-081` | `2027-01-01T01:22:08Z` | `70fd1bcafa7351ba` | `full-verbatim` | Script-Driven Verbatim Record Generation From Conversation History |
| `V-082` | `2027-01-01T01:53:49Z` | `078c4f7b9314ddf5` | `full-verbatim` | True Formal Bash Verification (Non-Ad-Hoc Guarantee) |
| `V-083` | `2027-01-01T01:55:53Z` | `63d7bc43799e74bf` | `clause-allowlisted` | Full Formal Verification Framework Direction Across Both Repos |
| `V-086` | `2027-01-01T02:04:15Z` | `3eb723b83a8b5f31` | `full-verbatim` | Forbid PCC Terminology |
| `V-088` | `2027-01-01T04:54:37Z` | `bd4ecacbbf26e7d3` | `full-verbatim` | Priority Realignment: Build Complete Formal Semantics First |
| `V-091` | `2027-01-01T04:58:23Z` | `7f76c9c54b9df07c` | `clause-allowlisted` | Phase 1 Goal: 100% Coverage of H2-2026 Trajectory Commands, Bash & Python Semantics, Full Replay & End-to-End Proof |
| `V-092` | `2027-01-01T04:58:46Z` | `5279f1a947f43db5` | `full-verbatim` | Zero Hand-Written Per-Command Semantics: Generic Verified Bash Interpreter & End-to-End General Verification |
| `V-094` | `2027-01-01T05:09:13Z` | `cd592421d6c26f7c` | `full-verbatim` | Authoritative Large Bash Test Suites & Real Execution Model (Non-Ad-Hoc) |
| `V-097` | `2027-01-01T05:39:02Z` | `3fee7e5c77cf17b2` | `full-verbatim` | Direct Vendoring of License-Compatible Open-Source Lean Proof Code (Bash, OS Environment, Syscall, Python) With Upstream License Headers |
| `V-098` | `2027-01-01T05:39:13Z` | `5a60c7437ff2d467` | `full-verbatim` | No External Third-Party Dependencies: Copy Compatible Upstream Code Directly In-Tree |
| `V-100` | `2027-01-01T05:51:12Z` | `257373e70ca9bbf2` | `full-verbatim` | Complete Open-Source Community Governance: LICENSE, NOTICE, CONTRIBUTING, AGENTS.md, and README |
| `V-118` | `2027-01-01T21:01:17Z` | `b817a87d2b30b13a` | `full-verbatim` | Cohesive Task Granularity: Avoid Over-Splitting Into Micro-PRs |

## Verbatim Entries

### V-029 — Origin: Verified Bash Semantics (`2026-12-31T04:27:58Z`, `full-verbatim`)

> 说起来有人对 bash 做过这样的吗

### V-030 — Origin: Bash & Linux Syscalls (`2026-12-31T04:28:29Z`, `full-verbatim`)

> bash 或者 linux 本身的 syscall 之类的?

### V-032 — High-Impact End-to-End Demo (`2026-12-31T04:33:49Z`, `full-verbatim`)

> 那你觉得做一下能不能有一些很大的 impact 的端到端的 demo

### V-033 — Lean 4 Policy Monitor & POSIX Parser (`2026-12-31T04:34:12Z`, `full-verbatim`)

> Lean 4 沙箱策略监控（Tether 路线）+ 精简 POSIX 解析器无注入证明 反而正在起势 解释一下

### V-037 — Zero-Sandbox Motivation (`2026-12-31T04:46:52Z`, `full-verbatim`)

> 在 Copy-on-Write 一次性沙箱里用 strace + 网络监控把真实副作用归约为 read/write/copy/uploadNet/downloadNet 还需要 sandbox?

### V-038 — Zero-Sandbox Direction (`2026-12-31T07:22:34Z`, `full-verbatim`)

> 我觉得其实可以完全不需要

### V-041 — Core Vision: Verified Bash, C Utilities & Python Semantics Without Sandbox (`2026-12-31T07:27:33Z`, `full-verbatim`)

> 因为我们还是不知道对应的用户态程序是怎么表达的，我想说的是对于 bash 和几个常用工具，包括 C 语言的语义做证明，也包括 Python。这样别人，比如说 agent 在提交一段 Python 代码的时候，我就可以知道这个应用能干嘛，一个 bash 的时候我也能知道这个应用能干嘛，那我他妈的就完全不需要 sandbox 了。 

### V-042 — Start Report & Implementation (`2026-12-31T07:30:23Z`, `full-verbatim`)

> 来开个 report，开始做，看看这个东西到底怎么做。 

### V-043 — Project Naming Exploration (`2026-12-31T07:34:23Z`, `full-verbatim`)

> veribox? 搜索一下咋样?

### V-045 — Terminology Accuracy (Not PCC) (`2026-12-31T07:36:00Z`, `full-verbatim`)

> Proof-Carrying Execution 不对吧?和 PCC 没啥关系?

### V-046 — Initial Naming & Killer Demo (`2026-12-31T07:36:59Z`, `full-verbatim`)

> verish 你看看? 然后你看看 killer 的 demo 是啥?

### V-047 — Scope Boundaries (No ActPlane, Self-Written C Tools Only, Real Trace Benchmark, OSS Standards) (`2026-12-31T07:39:17Z`, `full-verbatim`)

> ActPlane 兜底黑盒 不考虑; klean 证 C 工具自己写的才考虑; demo 要做一个完整的 benchmark 并且回放不少真实 agent trace 对吧? 具体仓库怎么做? 以开源项目要求?

### V-048 — Non-Flat Layout & Mature OSS Governance + docs/ (`2026-12-31T07:41:56Z`, `full-verbatim`)

> 不要平铺吧? 你看看整理一下, 也和 bpftime 等等成熟项目的治理模式对齐. 需要 docs 文档. 

### V-050 — Formal Spec Applications (Config & Memory Prediction) (`2026-12-31T12:10:42Z`, `full-verbatim`)

> 我有一个问题，假设给定配置和代码，给定一个执行轨迹的内存profiler 数据，给定软件完整的 spec，能不能算出配置变更之后的内存占用？还是别的方案更好？

### V-051 — Unique Capabilities of Complete Formal Specs in Lean (`2026-12-31T12:13:34Z`, `full-verbatim`)

> 我说的是有完整的软件的形式化spec，比如lean，能做到啥原本不可能的事情或者很难的，说说？

### V-052 — Simulator vs Formal Modeling Trade-Off (`2026-12-31T12:15:06Z`, `full-verbatim`)

> 我有一个问题，假设给定配置和代码，给定一个执行轨迹的内存profiler 数据，给定软件完整的 spec，能不能算出配置变更之后的内存占用？还是别的方案更好？这个是模拟器好还是形式化建模好？为啥？

### V-055 — Frozen Story & Design Check (`2026-12-31T21:07:58Z`, `full-verbatim`)

> story 和设计是不是冻结？做到啥了？

### V-056 — Beyond Strict Subsets (`2026-12-31T21:11:08Z`, `full-verbatim`)

> 严格子集 Bash / Python 解析器（对 eval/exec/ctypes/dunder 等动态特性 fail-closed）、策略加载、Lean verish-check 桥接；不止吧？

### V-057 — End-to-End Real Workload Traces (`2026-12-31T21:13:13Z`, `full-verbatim`)

> 是啊，我们端到端必须拿真实的许多 agent 轨迹

### V-058 — Immediate Real Trace Acquisition (`2026-12-31T21:13:33Z`, `full-verbatim`)

> 现在就去找和下载

### V-059 — Strict 2026 H2 Real Traces Only (`2026-12-31T21:21:49Z`, `full-verbatim`)

> 都要 2026 下半年的轨迹

### V-060 — Must Run End-to-End (`2026-12-31T21:22:00Z`, `full-verbatim`)

> 必须确保跑通

### V-065 — Mandatory End-to-End Verification (`2026-12-31T21:55:39Z`, `full-verbatim`)

> 必须端到端验证

### V-066 — Native Executor Boundary (exec.rs) (`2026-12-31T22:04:25Z`, `full-verbatim`)

> exec.rs 是啥

### V-067 — Verified Shell Semantics Scope (`2026-12-31T22:05:10Z`, `full-verbatim`)

> 也就是等于我们在自己做 bash？

### V-068 — Questioning Artificial Sandbox/Env Restrictions (`2026-12-31T22:05:41Z`, `full-verbatim`)

> 不放宽 openat2 + 空环境 + 固定路径安全边界 啥意思？搜索论文，没人做过类似的？

### V-069 — Core Generalization: Formally Verified Bash Language (`2026-12-31T22:56:39Z`, `clause-allowlisted`)

> 你对旁边这个 Linux 的要求你也得记住，包括所有东西都要。我说得每句话都要有明确的记录。

> 然后呢，我们核心是不是一个经过形式化验证的 bash 语言？这个东西是不是可以泛化，而不是只局限于这个，然后 agent 只是上面的一个用力。

### V-071 — Prove libc & OS Environment Boundaries Instead of Restricting Functionality (`2026-12-31T22:58:21Z`, `full-verbatim`)

> 我觉得你前面说的不放宽、空环境、固定路径安全边界这些都不应该做。我们核心的话，你要加上对于 libc 语义和整个操作系统的一些边界的证明，然后在初始化环境的时候去检查一下环境是不是符合要求，而不是说完全跳过去限制你的功能。我们不应该限制功能，而且我们应该提供对于 bash 以及对于环境的一个完整的证明，才能做到我们想要的需求。 

### V-072 — Repository Split: Complete Bash Lean Formalization (bash-lean) (`2026-12-31T23:02:08Z`, `full-verbatim`)

> 我觉得你应该拆分成两个仓库，一个叫 bash-lean，我想说的是，我们是不是可以提供一个完整的 bash 的 lean 证明？ 

### V-073 — Proceed Immediately (`2026-12-31T23:05:06Z`, `full-verbatim`)

> 对，那快去做。 

### V-075 — Upper Framework Rename Candidate (proofbox) (`2026-12-31T23:42:33Z`, `full-verbatim`)

> 上层执行框架 / 沙箱替代 proofbox？搜索

### V-076 — Keep Semantics Library Name (bash-lean) (`2026-12-31T23:42:41Z`, `full-verbatim`)

> 语义库保持 bash-lean。 

### V-077 — Confirm Upper Framework Rename (proofbox) (`2026-12-31T23:47:18Z`, `full-verbatim`)

> 对，就 proofbox

### V-078 — Rebuild Directory Names & Reorganize Layout (`2027-01-01T00:35:47Z`, `full-verbatim`)

> 我说目录名是不是也要重新构建一下，然后重新整理一下。 

### V-080 — Anti-Ad-Hoc Discipline & Periodic Drift Audit (`2027-01-01T01:04:01Z`, `full-verbatim`)

> 有没有 ad hoc 的或者混乱的，你看一下如何真的避免这件事情。然后如何避免你偏离我说的原话，是不是要有一个定期审期，比如说你呢扣掉时间检查一下。 

### V-081 — Script-Driven Verbatim Record Generation From Conversation History (`2027-01-01T01:22:08Z`, `full-verbatim`)

> 你要确保你可以从你的对话历史记录直接通过脚本生成我的原话记录。 

### V-082 — True Formal Bash Verification (Non-Ad-Hoc Guarantee) (`2027-01-01T01:53:49Z`, `full-verbatim`)

> 我们现在确保你做的是真正的 bash 的验证，不是一个 ad-hoc 的做法，是吧？ 

### V-083 — Full Formal Verification Framework Direction Across Both Repos (`2027-01-01T01:55:53Z`, `clause-allowlisted`)

> 我觉得都必须做完整的形式化验证，现在就开始做，确保框架是正确的方向

### V-086 — Forbid PCC Terminology (`2027-01-01T02:04:15Z`, `full-verbatim`)

> 禁止 pcc

### V-088 — Priority Realignment: Build Complete Formal Semantics First (`2027-01-01T04:54:37Z`, `full-verbatim`)

> 我觉得事情的重点是说先把完整的语义构建出来，你现在方向对吗？你仔细看看。 

### V-091 — Phase 1 Goal: 100% Coverage of H2-2026 Trajectory Commands, Bash & Python Semantics, Full Replay & End-to-End Proof (`2027-01-01T04:58:23Z`, `clause-allowlisted`)

> 我觉得第一阶段目标是说你去找，比如说刚下载了几个这个 agent 的轨迹，你把这些轨迹里面的每一个它用到的所有命令、所有的这个 bash 的语义、所有的 Python 的语义，找 2026 年下半年的这些，它总共多少条，全部建模出来，一条都不能有差，全部都能这个 replay 通过，并且验证过后它的执行模式跟你想象的跟你一模一样，也就是端到端的证明。

### V-092 — Zero Hand-Written Per-Command Semantics: Generic Verified Bash Interpreter & End-to-End General Verification (`2027-01-01T04:58:46Z`, `full-verbatim`)

> 目标是有一个通用的 bash 解释器，能够把这些东西，就是你不手写一行关于这个里面每个命令语义是什么样的，就能把这些东西端到端证明出来全部都是通用的。 

### V-094 — Authoritative Large Bash Test Suites & Real Execution Model (Non-Ad-Hoc) (`2027-01-01T05:09:13Z`, `full-verbatim`)

> 除了这个，还有什么比较大的 bash 环境，然后可以来做科里拉里的测试？不要 ad-hoc 地做，而是去真正实现整个 bash 的真实硬件模式吧。 

### V-097 — Direct Vendoring of License-Compatible Open-Source Lean Proof Code (Bash, OS Environment, Syscall, Python) With Upstream License Headers (`2027-01-01T05:39:02Z`, `full-verbatim`)

> 你也可以看看有什么能复用的代码，就是别人已经做过的一部分证明代码，可以进一步搜索一下。只要 license 不冲突，可以把它的代码直接复制进来，当然 license 头要加上，就是我们直接开始继续，就是可以节省一些我们的精力。可以找找。 比如说别人对 bash 有没有做一些 lean 的建模，比如说别人对系统环境有没有做一些 lean 的建模，别人对 syscall 有什么建模，这些东西。 

### V-098 — No External Third-Party Dependencies: Copy Compatible Upstream Code Directly In-Tree (`2027-01-01T05:39:13Z`, `full-verbatim`)

> 不要 share the party，直接复制进来。 

### V-100 — Complete Open-Source Community Governance: LICENSE, NOTICE, CONTRIBUTING, AGENTS.md, and README (`2027-01-01T05:51:12Z`, `full-verbatim`)

> 包括让社区贡献的主管的 LICENSE 也要写好，包括 AGENT.md，包括各种 LICENSE，各种 README 什么的都要写好。 

### V-118 — Cohesive Task Granularity: Avoid Over-Splitting Into Micro-PRs (`2027-01-01T21:01:17Z`, `full-verbatim`)

> 任务是不是不要切分太细碎。提醒注意？
