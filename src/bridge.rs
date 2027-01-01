use crate::frontend::{Program, policy::Policy};
use crate::runtime::env_audit::LiveEnvSnapshot;
use anyhow::{Context, Result, ensure};
use serde::{Deserialize, Serialize};
use std::{
    io::Write,
    path::Path,
    process::{Command, Stdio},
};

#[derive(Serialize)]
pub struct Request<'a> {
    pub version: u8,
    pub cwd: &'a Path,
    pub policy: &'a Policy,
    pub program: &'a Program,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub env_snapshot: Option<&'a LiveEnvSnapshot>,
}

#[derive(Deserialize, Serialize, PartialEq)]
#[serde(rename_all = "UPPERCASE")]
pub enum Verdict {
    Proved,
    Violation,
    Opaque,
}

#[derive(Deserialize, Serialize, Default)]
#[serde(deny_unknown_fields)]
pub struct Effects {
    reads: Vec<String>,
    writes: Vec<String>,
    deletes: Vec<String>,
    net: Vec<String>,
    execs: Vec<String>,
    tainted_flows: Vec<String>,
    opaque: bool,
}

#[derive(Deserialize, Serialize)]
#[serde(deny_unknown_fields)]
pub struct Report {
    version: u8,
    pub verdict: Verdict,
    pub reason: String,
    effects: Effects,
}

impl Report {
    pub fn opaque(reason: String) -> Self {
        Self {
            version: 1,
            verdict: Verdict::Opaque,
            reason,
            effects: Effects {
                opaque: true,
                ..Default::default()
            },
        }
    }
}

pub fn check(path: &Path, request: &Request<'_>) -> Result<Report> {
    if let Some(reason) = request.program.rejection() {
        return Ok(Report::opaque(reason.to_owned()));
    }
    ensure!(path.is_absolute(), "proofbox-check path must be absolute");
    let input = serde_json::to_vec(request)?;
    let mut child = Command::new(path)
        .stdin(Stdio::piped())
        .stdout(Stdio::piped())
        .spawn()
        .context("cannot start proofbox-check")?;
    let mut stdin = child.stdin.take().context("missing checker input")?;
    let sent = stdin.write_all(&input);
    drop(stdin);
    let output = child.wait_with_output()?;
    sent?;
    ensure!(
        output.status.success(),
        "proofbox-check failed: {}",
        output.status
    );
    let report: Report =
        serde_json::from_slice(&output.stdout).context("invalid checker output")?;
    ensure!(report.version == 1, "incompatible checker version");
    ensure!(
        report.verdict != Verdict::Proved || !report.effects.opaque,
        "inconsistent checker verdict"
    );
    Ok(report)
}
