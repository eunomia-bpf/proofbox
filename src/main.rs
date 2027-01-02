mod bridge;
mod frontend;
mod runtime {
    pub mod env_audit;
    pub mod exec;
}

use anyhow::{Context, Result, bail, ensure};
use bridge::{Report, Request, Verdict};
use clap::{Args, Parser, Subcommand};
use frontend::{Kind, Program, policy::Policy};
use serde::Deserialize;
use std::{
    env, fs,
    io::{BufRead, BufReader},
    path::{Path, PathBuf},
    process::ExitCode,
};

#[derive(Parser)]
#[command(version, about)]
struct Cli {
    #[command(subcommand)]
    action: Action,
    /// YAML or TOML policy. Relative policy paths resolve from cwd.
    #[arg(long, global = true)]
    policy: Option<PathBuf>,
    /// Absolute path to the trusted proofbox-check executable (default beside proofbox).
    #[arg(long, global = true)]
    checker: Option<PathBuf>,
}

#[derive(Subcommand)]
enum Action {
    /// Print the checker report as JSON.
    Check {
        #[command(flatten)]
        input: Input,
        /// Print only the request. Does not check or execute it.
        #[arg(long)]
        emit_ir: bool,
    },
    /// Execute an approved native plan.
    Run(Input),
    /// Check JSON Lines records with kind and source fields. Never execute.
    Replay {
        file: PathBuf,
        /// Stop on checker transport or protocol errors instead of reporting OPAQUE.
        #[arg(long)]
        strict: bool,
    },
}

#[derive(Args)]
struct Input {
    #[arg(long, value_enum, default_value = "sh")]
    lang: Kind,
    #[arg(
        short = 'c',
        long,
        conflicts_with = "file",
        required_unless_present = "file"
    )]
    code: Option<String>,
    #[arg(long)]
    file: Option<PathBuf>,
}

impl Input {
    fn parse(self) -> Result<Program> {
        let text = match (self.code, self.file) {
            (Some(code), None) => code,
            (None, Some(path)) => fs::read_to_string(path)?,
            _ => bail!("supply one of --code and --file"),
        };
        Ok(Program::parse(self.lang, &text))
    }

    /// The program as `check` sends it to the checker, with glob
    /// file operands lowered to their directories.
    fn parse_for_check(self) -> Result<Program> {
        let text = match (self.code, self.file) {
            (Some(code), None) => code,
            (None, Some(path)) => fs::read_to_string(path)?,
            _ => bail!("supply one of --code and --file"),
        };
        Ok(Program::for_check(self.lang, &text))
    }
}

#[derive(Deserialize)]
#[serde(deny_unknown_fields)]
struct Trace {
    kind: Kind,
    source: String,
}

struct ContextData {
    cwd: PathBuf,
    policy: Policy,
    checker: PathBuf,
}

impl ContextData {
    fn request<'a>(&'a self, program: &'a Program) -> Request<'a> {
        Request {
            version: 1,
            cwd: &self.cwd,
            policy: &self.policy,
            program,
            env_snapshot: None,
        }
    }

    fn check(&self, request: &Request<'_>) -> Report {
        bridge::check(&self.checker, request)
            .unwrap_or_else(|err| Report::opaque(format!("{err:#}")))
    }

    fn replay(&self, path: &Path, strict: bool) -> Result<ExitCode> {
        let mut code = ExitCode::SUCCESS;
        for (index, line) in BufReader::new(fs::File::open(path)?).lines().enumerate() {
            let trace: Trace = serde_json::from_str(&line?)?;
            let program = Program::for_check(trace.kind, &trace.source);
            let report = if strict {
                bridge::check(&self.checker, &self.request(&program))
                    .with_context(|| format!("checker error at record {}", index + 1))?
            } else {
                self.check(&self.request(&program))
            };
            println!("{}", serde_json::to_string(&report)?);
            if report.verdict != Verdict::Proved {
                code = ExitCode::from(2);
            }
        }
        Ok(code)
    }
}

fn main() -> Result<ExitCode> {
    let cli = Cli::parse();
    let cwd = env::current_dir()?;
    let policy = Policy::load(&cli.policy.context("missing --policy")?, &cwd)?;
    let checker = cli
        .checker
        .unwrap_or(env::current_exe()?.with_file_name("proofbox-check"));
    let ctx = ContextData {
        cwd,
        policy,
        checker,
    };
    match cli.action {
        Action::Replay { file, strict } => ctx.replay(&file, strict),
        Action::Check { input, emit_ir } => {
            let program = input.parse_for_check()?;
            if emit_ir {
                println!("{}", serde_json::to_string(&ctx.request(&program))?);
                return Ok(ExitCode::SUCCESS);
            }
            let report = ctx.check(&ctx.request(&program));
            println!("{}", serde_json::to_string(&report)?);
            Ok(if report.verdict == Verdict::Proved {
                ExitCode::SUCCESS
            } else {
                ExitCode::from(2)
            })
        }
        Action::Run(input) => {
            let program = input.parse()?;
            if let Some(reason) = program.rejection() {
                bail!("run rejected: {reason}");
            }
            let plan = runtime::exec::Pipeline::build(&program)?;
            let snapshot = plan.snapshot(&ctx.cwd, &ctx.policy)?;
            let request = Request {
                env_snapshot: Some(&snapshot),
                ..ctx.request(&program)
            };
            let report = ctx.check(&request);
            ensure!(
                report.verdict == Verdict::Proved,
                "run rejected: {}",
                report.reason
            );
            let status = plan.run(&ctx.policy, &ctx.cwd, &snapshot)?;
            Ok(ExitCode::from(
                status
                    .code()
                    .and_then(|v| u8::try_from(v).ok())
                    .unwrap_or(1),
            ))
        }
    }
}
