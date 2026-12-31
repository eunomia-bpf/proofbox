use anyhow::{Result, ensure};
use serde_json::{Value, json};
use std::{fs, os::unix::fs::symlink, process::Command};
use tempfile::{TempDir, tempdir};

struct Fixture(TempDir);

impl Fixture {
    fn new() -> Result<Self> {
        let dir = tempdir()?;
        fs::write(
            dir.path().join("rules.yaml"),
            "read_allow: [.]\nwrite_allow: [out]\nsecret_paths: [.env]\n",
        )?;
        fs::create_dir(dir.path().join("out"))?;
        Ok(Self(dir))
    }

    fn cli(&self) -> Command {
        let mut cmd = Command::new(env!("CARGO_BIN_EXE_verish"));
        cmd.current_dir(self.0.path())
            .args(["--policy", "rules.yaml", "--checker"])
            .arg(self.0.path().join("verish-check"));
        cmd
    }

    fn ast(&self, kind: &str, code: &str) -> Result<Value> {
        let output = self
            .cli()
            .args(["check", "--emit-ir", "--lang", kind, "-c", code])
            .output()?;
        ensure!(output.status.success(), "{:?}", output);
        let request: Value = serde_json::from_slice(&output.stdout)?;
        assert_eq!(request["version"], 1);
        assert_eq!(request["program"]["kind"], kind);
        Ok(request["program"]["ast"].clone())
    }

    // Test-only protocol peer. It exercises the process boundary without
    // attributing any result to a proof.
    fn peer(&self, response: &str, exit: i32) -> Result<()> {
        let source = self.0.path().join("peer.py");
        fs::write(
            &source,
            format!(
                r#"#!/usr/bin/python3 -IS
import json, os, sys
request = json.load(sys.stdin)
assert request["version"] == 1
assert request["cwd"] == os.getcwd()
assert request["policy"]["read_allow"] == [os.getcwd()]
assert "TEST_INHERITED" not in os.environ
print({response:?})
sys.exit({exit})
"#
            ),
        )?;
        // Only the installer opens the executable for writing. Parallel
        // tests can otherwise inherit a writable descriptor during fork,
        // causing the next exec to fail with ETXTBSY.
        let status = Command::new("/usr/bin/install")
            .args(["-m", "700"])
            .arg(source)
            .arg(self.0.path().join("verish-check"))
            .status()?;
        ensure!(status.success(), "could not install test peer");
        Ok(())
    }
}

fn report(verdict: &str) -> Value {
    json!({"version": 1, "verdict": verdict, "reason": "fixture", "effects": {
        "reads": [], "writes": [], "deletes": [], "net": [], "execs": [],
        "tainted_flows": [], "opaque": verdict == "OPAQUE"
    }})
}

#[test]
fn precedence_quotes_and_redirects() -> Result<()> {
    let f = Fixture::new()?;
    let ast = f.ast(
        "sh",
        r#"cat < in | grep "two words" && echo '$x' >> out/log || false; true"#,
    )?;
    assert_eq!(ast["op"], "seq");
    assert_eq!(ast["left"]["op"], "or");
    let and = &ast["left"]["left"];
    assert_eq!(and["op"], "and");
    assert_eq!(and["left"]["op"], "pipe");
    assert_eq!(and["left"]["left"]["redirects"][0]["kind"], "in");
    assert_eq!(and["left"]["right"]["args"], json!([{"lit":"two words"}]));
    assert_eq!(and["right"]["args"], json!([{"lit":"$x"}]));
    assert_eq!(and["right"]["redirects"][0]["kind"], "append");
    Ok(())
}

#[test]
fn structured_shell_and_embedding() -> Result<()> {
    let f = Fixture::new()?;
    let tree = f.ast(
        "sh",
        r#"for x in a b; do
if true; then echo "item:$x"; else echo no; fi
done"#,
    )?;
    assert_eq!(tree["op"], "for_in");
    assert_eq!(tree["body"]["op"], "if_else");
    assert_eq!(
        tree["body"]["then_branch"]["args"][0],
        json!({"concat":[{"lit":"item:"},{"var":"x"}]})
    );
    let py = f.ast("py", "print('ok')")?;
    assert_eq!(py["stmts"][0]["expr"]["e"], "stdout");
    assert_eq!(
        f.ast("sh", r#"python3 -c "print('ok')""#)?["embedded_py"],
        py
    );
    let ast = f.ast(
        "py",
        "from pathlib import Path\nx = Path('data').read_text()\nprint(x)",
    )?;
    assert_eq!(ast["stmts"][1]["expr"]["e"], "path_read");
    Ok(())
}

#[test]
fn json_tool_preserves_the_file_read_and_shell_output() -> Result<()> {
    let f = Fixture::new()?;
    let file = "data/team's report.json";
    let tree = f.ast("sh", &format!(r#"python3 -m json.tool "{file}" > out/log"#))?;
    assert_eq!(
        tree,
        json!({
            "op":"simple", "cmd":{"lit":"python3"},
            "args":[{"lit":"-m"},{"lit":"json.tool"},{"lit":file}],
            "redirects":[{"kind":"out","target":{"lit":"out/log"}}],
            "env_assigns":[],
            "embedded_py":{"stmts":[
                {"op":"import","module":"json.tool","names":[]},
                {"op":"expr","expr":{"e":"stdout","val":{"e":"call_pure","args":[
                    {"e":"open","mode":"r","path":{"e":"lit_str","v":file}}
                ]}}}
            ]}
        })
    );
    let pipe = f.ast("sh", "python3 -m json.tool .env | wc -l >> out/log")?;
    assert_eq!(pipe["op"], "pipe");
    let read = &pipe["left"]["embedded_py"]["stmts"][1]["expr"]["val"]["args"][0];
    assert_eq!(read["path"]["v"], ".env");
    assert_eq!(pipe["right"]["redirects"][0]["kind"], "append");
    assert!(!f.0.path().join("out/log").exists());
    Ok(())
}

#[test]
fn json_tool_requires_one_literal_input_and_no_options() -> Result<()> {
    let f = Fixture::new()?;
    for args in [
        "json.tool",
        "json.tool -",
        "json.tool ''",
        "json.tool --help",
        "json.tool --compact data",
        "json.tool data --indent 2",
        "json.tool data report",
        "json.tool $file",
        "json.tool \"dir/$file\"",
        "json.tool /data",
        "json.tool dir/../data",
        "json.tool dir/",
        "json.tool 'two\nlines'",
        "json data",
        "other.tool data",
    ] {
        let source = format!("python3 -m {args} | wc -l");
        assert_eq!(f.ast("sh", &source)?["op"], "opaque", "{source}");
    }
    assert_eq!(f.ast("py", "import json.tool")?["stmts"][0]["op"], "opaque");
    Ok(())
}

#[test]
fn json_tool_stops_before_native_output_even_after_approval() -> Result<()> {
    let f = Fixture::new()?;
    f.peer(&report("PROVED").to_string(), 0)?;
    fs::write(f.0.path().join("data"), "{}")?;
    for code in [
        "python3 -m json.tool data > out/log",
        "python3 -m json.tool data | wc -l > out/log",
    ] {
        let out = f.cli().args(["run", "-c", code]).output()?;
        assert_eq!(out.status.code(), Some(1));
        assert_eq!(
            String::from_utf8(out.stderr)?.trim(),
            "Error: unsupported native Python statement"
        );
        assert!(out.stdout.is_empty());
        assert!(!f.0.path().join("out/log").exists());
    }
    Ok(())
}

#[test]
fn unsupported_constructs_are_opaque() -> Result<()> {
    let f = Fixture::new()?;
    for code in [
        "$cmd a",
        "echo $(pwd)",
        "echo `pwd`",
        "eval x",
        "echo a |",
        "echo '",
        "sed -i 's/a/b/' data",
        "awk 'getline'",
        "find . -delete",
        "git push",
        "python3 -c 'exec(x)'",
    ] {
        assert_eq!(f.ast("sh", code)?["op"], "opaque", "{code}");
    }
    for code in [
        "import ctypes",
        "exec(x)",
        "eval(x)",
        "compile(x)",
        "getattr(x,y)",
        "setattr(x,y,z)",
        "x.__class__",
        "'x'.format()",
        "__import__(x)",
    ] {
        let tree = f.ast("py", &format!("a = 1\n{code}"))?;
        assert_eq!(tree["stmts"][0]["op"], "opaque", "{code}");
        assert_eq!(tree["stmts"][0]["line"], 2);
    }
    Ok(())
}

#[test]
fn untrusted_responses_cannot_authorize_writes() -> Result<()> {
    let f = Fixture::new()?;
    let run = || f.cli().args(["run", "-c", "echo ok > out/log"]).output();
    assert!(!run()?.status.success());
    let mut inconsistent = report("PROVED");
    inconsistent["effects"]["opaque"] = json!(true);
    let mut old = report("PROVED");
    old["version"] = json!(0);
    for (reply, exit) in [
        ("invalid".to_string(), 0),
        (json!({"verdict":"PROVED"}).to_string(), 0),
        (report("PROVED").to_string(), 1),
        (inconsistent.to_string(), 0),
        (old.to_string(), 0),
        (report("VIOLATION").to_string(), 0),
        (report("OPAQUE").to_string(), 0),
    ] {
        f.peer(&reply, exit)?;
        assert!(!run()?.status.success(), "{reply}");
    }
    assert!(!f.0.path().join("out/log").exists());
    Ok(())
}

#[test]
fn native_pipeline_and_python() -> Result<()> {
    let f = Fixture::new()?;
    f.peer(&report("PROVED").to_string(), 0)?;
    fs::write(f.0.path().join("data"), "green\nblue\ngreen\n")?;
    let output = f
        .cli()
        .env("TEST_INHERITED", "present")
        .env("PATH", "/missing")
        .args(["run", "-c", "cat data | grep green | wc -l > out/count"])
        .output()?;
    ensure!(output.status.success(), "{:?}", output);
    assert_eq!(fs::read_to_string(f.0.path().join("out/count"))?, "2\n");
    let output = f
        .cli()
        .args(["run", "--lang", "py", "-c", r#"print("a 'quoted' string")"#])
        .output()?;
    ensure!(output.status.success(), "{:?}", output);
    assert_eq!(output.stdout, b"a 'quoted' string\n");
    Ok(())
}

#[test]
fn native_guards_precede_truncation() -> Result<()> {
    let f = Fixture::new()?;
    f.peer(&report("PROVED").to_string(), 0)?;
    let path = f.0.path();
    fs::write(path.join("data"), "original")?;
    fs::write(path.join(".env"), "private")?;
    symlink("../data", path.join("out/link"))?;
    for code in [
        "echo new > out/link",
        "echo new > data",
        "cat .env > out/log",
        "cat ../data > out/log",
        "echo ok > out/log | wc",
        "echo ok > out/log; false",
        "echo $x > out/log",
        "echo ok | git status > out/log",
    ] {
        let output = f.cli().args(["run", "-c", code]).output()?;
        assert!(!output.status.success(), "{code}");
        assert!(output.stdout.is_empty());
        assert!(!path.join("out/log").exists());
    }
    assert_eq!(fs::read_to_string(path.join("data"))?, "original");
    Ok(())
}

#[test]
fn toml_replay_is_analysis_only() -> Result<()> {
    let f = Fixture::new()?;
    f.peer(&report("PROVED").to_string(), 0)?;
    let path = f.0.path();
    fs::write(
        path.join("rules.toml"),
        "read_allow = ['.']\nwrite_allow = ['out']",
    )?;
    fs::write(
        path.join("commands.jsonl"),
        r#"{"kind":"sh","source":"echo ok > out/log"}
{"kind":"py","source":"unknown()"}
"#,
    )?;
    let output = Command::new(env!("CARGO_BIN_EXE_verish"))
        .current_dir(path)
        .args([
            "replay",
            "commands.jsonl",
            "--policy",
            "rules.toml",
            "--checker",
        ])
        .arg(path.join("verish-check"))
        .output()?;
    assert_eq!(output.status.code(), Some(2));
    let lines = String::from_utf8(output.stdout)?
        .lines()
        .map(serde_json::from_str::<Value>)
        .collect::<Result<Vec<_>, _>>()?;
    assert_eq!(lines[0]["verdict"], "PROVED");
    assert_eq!(lines[1]["verdict"], "OPAQUE");
    assert!(!path.join("out/log").exists());
    Ok(())
}

#[test]
fn bounded_parsing_distinguishes_syntax_from_data() -> Result<()> {
    let f = Fixture::new()?;
    let literal = "/".repeat(500);
    let tree = f.ast("py", &format!("print('{literal}')"))?;
    assert_eq!(tree["stmts"][0]["expr"]["val"]["v"], literal);
    assert_eq!(
        f.ast("py", &"x = 1\n".repeat(100))?["stmts"][0]["op"],
        "opaque"
    );
    assert_eq!(f.ast("sh", &"if ".repeat(50))?["op"], "opaque");
    Ok(())
}

#[test]
fn policy_errors_stop_before_checking() -> Result<()> {
    let f = Fixture::new()?;
    f.peer(&report("PROVED").to_string(), 0)?;
    for invalid in [
        "write_alow: [out]",
        "read_allow: [../]",
        "write_allow: true",
    ] {
        fs::write(f.0.path().join("rules.yaml"), invalid)?;
        let output = f.cli().args(["check", "-c", "true"]).output()?;
        assert!(!output.status.success());
        assert!(output.stdout.is_empty());
    }
    Ok(())
}

#[test]
fn strict_replay_separates_opaque_syntax_from_checker_errors() -> Result<()> {
    let f = Fixture::new()?;
    fs::write(
        f.0.path().join("records.jsonl"),
        "{\"kind\":\"py\",\"source\":\"print(\"}\n{\"kind\":\"sh\",\"source\":\"echo ready\"}\n",
    )?;
    let replay = || {
        f.cli()
            .args(["replay", "--strict", "records.jsonl"])
            .output()
    };
    for reply in [None, Some("invalid")] {
        if let Some(body) = reply {
            f.peer(body, 0)?;
        }
        let out = replay()?;
        assert_eq!(out.status.code(), Some(1));
        assert!(String::from_utf8(out.stderr)?.contains("checker error at record 2"));
        let row: Value = serde_json::from_slice(&out.stdout)?;
        assert_eq!(row["verdict"], "OPAQUE");
    }
    f.peer(&report("VIOLATION").to_string(), 0)?;
    let out = replay()?;
    assert_eq!(out.status.code(), Some(2));
    assert_eq!(String::from_utf8(out.stdout)?.lines().count(), 2);
    Ok(())
}

#[test]
fn observed_refusals_with_protocol_fixture() -> Result<()> {
    if Command::new("strace").arg("-V").output().is_err() {
        eprintln!("Skipping process observations because strace is unavailable");
        return Ok(());
    }
    let f = Fixture::new()?;
    f.peer(&report("PROVED").to_string(), 0)?;
    let traces = tempfile::Builder::new()
        .prefix("verish-observations-")
        .tempdir()?
        .keep();
    eprintln!("Process traces in {}", traces.display());
    let out = Command::new("python3")
        .args([
            "tests/redteam/refusals.py",
            "--verish",
            env!("CARGO_BIN_EXE_verish"),
            "--checker",
        ])
        .arg(f.0.path().join("verish-check"))
        .arg("--evidence")
        .arg(traces.join("observations"))
        .output()?;
    ensure!(out.status.success(), "{out:?}");
    let result: Value = serde_json::from_slice(&out.stdout)?;
    assert_eq!(result["control"], "verish run");
    assert_eq!(result["guarded"], 6);
    assert_eq!(result["passed"], result["total"]);
    Ok(())
}

#[test]
fn python_data_reductions_preserve_reads_through_assignments() -> Result<()> {
    let f = Fixture::new()?;
    let file = json!({"e":"open","mode":"r","path":{"e":"lit_str","v":"data"}});
    let pure = |input: Value| json!({"e":"call_pure","args":[input]});
    let rows = json!({"e":"var","name":"rows"});
    for (source, module, assigned, printed) in [
        (
            r#"import json; rows = map(json.loads, open("data")); print(sum(map(len, rows)))"#,
            "json",
            pure(file.clone()),
            pure(pure(rows.clone())),
        ),
        (
            r#"import statistics; rows = list(map(int, open("data", "r"))); print(statistics.median(rows))"#,
            "statistics",
            pure(pure(file.clone())),
            pure(rows.clone()),
        ),
    ] {
        let tree = f.ast("py", source)?;
        assert_eq!(
            tree,
            f.ast("sh", &format!("python3 -c '{source}'"))?["embedded_py"]
        );
        assert_eq!(
            tree["stmts"],
            json!([
                {"op":"import","module":module,"names":[]},
                {"op":"assign","var":"rows","expr":assigned},
                {"op":"expr","expr":{"e":"stdout","val":printed}}
            ])
        );
    }
    let tree = f.ast(
        "py",
        "import statistics; print(statistics.stdev(map(int,open('data'))))",
    )?;
    assert_eq!(tree["stmts"][1]["expr"]["val"], pure(pure(file)));
    Ok(())
}

#[test]
fn python_data_reductions_keep_keyed_inputs() -> Result<()> {
    let f = Fixture::new()?;
    for op in ["max", "sorted"] {
        for key in ["len", "int"] {
            let source = format!("import os; print({op}(open(os.getenv('INPUT')), key={key}))");
            let tree = f.ast("py", &source)?;
            assert_eq!(
                tree["stmts"][1]["expr"]["val"],
                json!({
                    "e":"call_pure","args":[{"e":"open","mode":"r","path":{
                        "e":"env_read","key":{"e":"lit_str","v":"INPUT"}
                    }}]
                })
            );
        }
    }
    Ok(())
}

#[test]
fn python_data_reductions_reject_extra_dependencies() -> Result<()> {
    let f = Fixture::new()?;
    for code in [
        "map(convert, rows)",
        "map(other.loads, rows)",
        "map(json.load, rows)",
        "map(int, rows, extra)",
        "map(int, rows, strict=True)",
        "map(len, open('data', 'w'))",
        "list(map(int, open('data', 'rb')))",
        "sum(map(int, open('data').read()))",
        "sum(map(int, rows), other)",
        "max(rows, key=other)",
        "max(rows, key=len, default=other)",
        "sorted(rows, key=lambda x: len(x))",
        "sorted(rows, key=int, reverse=True)",
        "sorted(rows, **options)",
        "sorted(rows, other=int)",
        "unknown(rows, key=int)",
        "statistics.stdev(rows, other)",
        "statistics.median(rows, extra=True)",
        "statistics.median(unknown())",
        "import statistics as stats",
    ] {
        let tree = f.ast("py", &format!("import statistics; import json\n{code}"))?;
        assert_eq!(tree["stmts"][0]["op"], "opaque", "{code}");
        assert_eq!(tree["stmts"][0]["line"], 2, "{code}");
        assert!(tree["stmts"].get(1).is_none());
    }
    for symbol in [
        "map",
        "int",
        "len",
        "list",
        "sum",
        "max",
        "sorted",
        "statistics",
        "json",
    ] {
        let tree = f.ast("py", &format!("{symbol} = other"))?;
        assert_eq!(tree["stmts"][0]["op"], "opaque", "{symbol}");
    }
    assert_eq!(
        f.ast("sh", "python3 -c 'print(sum(map(f, rows)))'")?["op"],
        "opaque"
    );
    Ok(())
}

#[test]
fn python_data_reductions_stop_before_native_output() -> Result<()> {
    let f = Fixture::new()?;
    f.peer(&report("PROVED").to_string(), 0)?;
    for source in [
        r#"print(sum(map(int, open("data"))))"#,
        r#"print(sorted(open("data"), key=int))"#,
    ] {
        let shell = format!("python3 -c '{source}' > out/log");
        assert_eq!(f.ast("sh", &shell)?["op"], "simple");
        for (kind, program) in [("py", source), ("sh", shell.as_str())] {
            let out = f
                .cli()
                .args(["run", "--lang", kind, "-c", program])
                .output()?;
            assert_eq!(out.status.code(), Some(1));
            assert_eq!(
                String::from_utf8(out.stderr)?.trim(),
                "Error: expected a literal print argument"
            );
            assert!(out.stdout.is_empty());
            assert!(!f.0.path().join("out/log").exists());
        }
    }
    Ok(())
}

#[test]
fn git_history_queries_preserve_literals() -> Result<()> {
    let f = Fixture::new()?;
    let ast = f.ast(
        "sh",
        "git log --reverse -3 --format='%h %s' -- docs src/main.rs > out/log",
    )?;
    assert_eq!(
        ast["args"],
        json!([
            {"lit":"log"}, {"lit":"--reverse"}, {"lit":"-3"}, {"lit":"--format=%h %s"},
            {"lit":"--"}, {"lit":"docs"}, {"lit":"src/main.rs"}
        ])
    );
    assert_eq!(ast["redirects"][0]["target"]["lit"], "out/log");
    for code in [
        "git log -1 --format=%cs -- docs/ir-schema.md",
        "git log --oneline",
        "git diff --numstat origin/main...HEAD",
        "git diff --stat origin/main HEAD -- src/main.rs",
        "git diff --cached --name-only",
        "git show -s --format=%cs HEAD",
        "git show --stat --oneline HEAD",
        "git rev-parse --show-toplevel",
    ] {
        assert_eq!(f.ast("sh", code)?["op"], "simple", "{code}");
    }
    for code in [
        "git log --stat",
        "git log -0",
        "git log --format=%x",
        "git log --format=%s src",
        "git log --format=%s --",
        "git log --format=%cs -- ../docs",
        "git log --format=%h -- $file",
        "git diff --stat HEAD",
        "git diff --numstat ...HEAD",
        "git diff --numstat main...v1...HEAD",
        "git diff --numstat main....HEAD",
        "git diff --stat main..v1 HEAD",
        "git diff --stat main HEAD extra",
        "git diff --stat main HEAD -- 'src/*'",
        "git show -s --format=%h HEAD extra",
    ] {
        assert_eq!(f.ast("sh", code)?["op"], "opaque", "{code}");
    }
    Ok(())
}

#[test]
fn git_metadata_queries_preserve_filters_and_pipeline() -> Result<()> {
    let f = Fixture::new()?;
    let tree = f.ast(
        "sh",
        "git ls-files -s -- 'docs/*.md' '*.rs' | wc -l > out/log",
    )?;
    assert_eq!(tree["op"], "pipe");
    assert_eq!(tree["left"]["cmd"], json!({"lit":"git"}));
    assert_eq!(
        tree["left"]["args"],
        json!([
            {"lit":"ls-files"}, {"lit":"-s"}, {"lit":"--"},
            {"lit":"docs/*.md"}, {"lit":"*.rs"}
        ])
    );
    assert_eq!(tree["right"]["args"], json!([{"lit":"-l"}]));
    assert_eq!(tree["right"]["redirects"][0]["target"]["lit"], "out/log");
    for code in [
        "git --version",
        "git rev-list --count HEAD",
        "git rev-list --count origin/main -- src",
        "git ls-tree -r --name-only HEAD",
        "git ls-tree -r --name-only v1.0 -- docs",
        "git ls-files -s",
        "git ls-files --stage src/main.rs",
        "git ls-files 'docs/*.md'",
    ] {
        assert_eq!(f.ast("sh", code)?["op"], "simple", "{code}");
    }
    Ok(())
}

#[test]
fn unsupported_git_filters_reject_the_whole_report() -> Result<()> {
    let f = Fixture::new()?;
    for args in [
        "--version extra",
        "rev-list --count",
        "rev-list --count --all",
        "rev-list --count HEAD main",
        "rev-list --count main..HEAD",
        "ls-tree -r --name-only $rev",
        "ls-tree -r --name-only HEAD -- '*.rs'",
        "ls-files --",
        "ls-files -s --stage",
        "ls-files --others",
        "ls-files $file",
        "ls-files docs/*.md",
        "ls-files '../*.rs'",
        "ls-files '/src/*.rs'",
        "ls-files 'src/**/*.rs'",
        "ls-files 'src/*.'",
        "ls-files '*.rs' --stage",
        "ls-files ':(glob)*.rs'",
    ] {
        let code = format!("git {args} | wc -l > out/log");
        assert_eq!(f.ast("sh", &code)?["op"], "opaque", "{code}");
    }
    Ok(())
}

#[test]
fn awk_reports_preserve_program_and_input_order() -> Result<()> {
    let f = Fixture::new()?;
    let source = "NR > 1 { total += $3 } END { print total }";
    let ast = f.ast("sh", &format!("awk '{source}' a b | wc -l"))?;
    assert_eq!(
        ast["left"]["args"],
        json!([{"lit":source},{"lit":"a"},{"lit":"b"}])
    );
    for code in [
        "awk '{print}'",
        "awk 'NF {print $10}' data",
        "awk '{n += $1} END {print n}' data",
        "awk 'NF {n++} END {print n}' data",
        "awk 'length > max {max=length} END {print max}' data",
        "awk 'NR>1 {count++} END {print count}' data",
    ] {
        assert_eq!(f.ast("sh", code)?["op"], "simple", "{code}");
    }
    for code in [
        "awk 'NF {n++}' data",
        "awk 'NF {n++} END {print total}' data",
        "awk 'NF {n++} END {print n} extra' data",
        "awk '{print $2} {print $3}' data",
        "awk '{print $1,$2}' data",
        "awk 'NR> {print $3}' data",
        "awk '{print $}' data",
        "awk '{print $1}' n=3 data",
        "awk -F, '{print $1}' data",
        "awk '{print $3}' $data",
        "awk 'length > n {max=length} END {print max}' data",
        "awk '{print $1}\n' data",
    ] {
        assert_eq!(f.ast("sh", code)?["op"], "opaque", "{code}");
    }
    Ok(())
}

#[test]
fn line_reports_preserve_patterns_operands_and_redirects() -> Result<()> {
    let f = Fixture::new()?;
    let pattern = r"/^\[dependencies\]/,/^$/p";
    let sed = f.ast("sh", &format!("sed -n '{pattern}' Cargo.toml > out/deps"))?;
    assert_eq!(sed["cmd"], json!({"lit":"sed"}));
    assert_eq!(
        sed["args"],
        json!([{"lit":"-n"}, {"lit":pattern}, {"lit":"Cargo.toml"}])
    );
    assert_eq!(
        sed["redirects"],
        json!([{"kind":"out", "target":{"lit":"out/deps"}}])
    );

    let range = "/pub struct Report/,/^}/";
    let pipe = f.ast(
        "sh",
        &format!("awk '{range}' a 'b c' | sed 's/^ *- run: //'"),
    )?;
    assert_eq!(pipe["op"], "pipe");
    assert_eq!(
        pipe["left"]["args"],
        json!([{"lit":range}, {"lit":"a"}, {"lit":"b c"}])
    );
    assert_eq!(pipe["right"]["args"], json!([{"lit":"s/^ *- run: //"}]));
    for code in [
        "sed -n '2,4p' data",
        "sed -n -e '34p' data",
        "sed -n '/^enum Action/,/^}/p' src/main.rs",
        "sed -n '/^name = /p' data",
        "sed 's/src/source/g' data",
        "awk '/^version = / {print $3}' Cargo.lock",
        "awk '/end$/ {print}' data",
    ] {
        assert_eq!(f.ast("sh", code)?["op"], "simple", "{code}");
    }
    Ok(())
}

#[test]
fn line_reports_require_one_complete_program() -> Result<()> {
    let f = Fixture::new()?;
    for code in [
        "sed -n '0,4p' data",
        "sed -n '2,p' data",
        "sed -n '2,4,6p' data",
        "sed -n '2,4p;6p' data",
        "sed -n '/start/,/end/p\n1p' data",
        "sed -n '/a/,/b/p' -e '1p' data",
        "sed -n '/[a-z]/,/b/p' data",
        "sed -n '/x/,//p' data",
        "sed 's/^ *//g' data",
        "sed 's/^ *- run: //g/' data",
        "sed 's/^ *- run: //p' data",
        "awk '/one/,/two/,/three/' data",
        "awk '/one/,/two/ {print}' data",
        "awk '/one/,/two/' key=value",
        "awk '/one/,/two/' $file",
        "awk '/one/ {print $1} {print $2}' data",
        "awk '/one/ {print $1}' -v n=2 data",
    ] {
        let query = format!("echo first | {code} > out/report");
        assert_eq!(f.ast("sh", &query)?["op"], "opaque", "{code}");
    }
    Ok(())
}

#[test]
fn analysis_only_reports_stop_before_output_creation() -> Result<()> {
    let f = Fixture::new()?;
    f.peer(&report("PROVED").to_string(), 0)?;
    for code in [
        "git log -1 --format=%h -- src > out/log",
        "sed -n '2,4p' data",
        "sed -n '/start/,/end/p' data > out/log",
        "awk '/start/,/end/' data > out/log",
        "echo sample | sed 's/^ *sample//' > out/log",
        "awk 'NF {count++} END {print count}' data > out/log",
        "git rev-list --count HEAD > out/log",
        "git ls-tree -r --name-only HEAD > out/log",
        "git ls-files 'docs/*.md' | wc -l > out/log",
        "git --version > out/log",
    ] {
        let output = f.cli().args(["run", "-c", code]).output()?;
        assert_eq!(output.status.code(), Some(1));
        assert_eq!(
            String::from_utf8(output.stderr)?.trim(),
            "Error: unsupported native invocation"
        );
        assert!(output.stdout.is_empty());
        assert!(!f.0.path().join("out/log").exists());
    }
    Ok(())
}

#[test]
fn python_manifest_queries_preserve_the_source_and_mode() -> Result<()> {
    let f = Fixture::new()?;
    let code =
        r#"import tomllib; print(sorted(tomllib.load(open("Cargo.toml","rb"))["dependencies"]))"#;
    let ast = f.ast("py", code)?;
    assert_eq!(
        ast,
        f.ast("sh", &format!("python3 -c '{code}'"))?["embedded_py"]
    );
    let file = json!({"e":"open","mode":"rb","path":{"e":"lit_str","v":"Cargo.toml"}});
    let load = json!({"e":"call_pure","args":[file]});
    let index = json!({"e":"call_pure","args":[load,{"e":"lit_str","v":"dependencies"}]});
    assert_eq!(
        ast["stmts"],
        json!([
            {"op":"import","module":"tomllib","names":[]},
            {"op":"expr","expr":{"e":"stdout","val":{"e":"call_pure","args":[index]}}}
        ])
    );

    let tree = f.ast(
        "py",
        "import tomllib\ndata = tomllib.loads(open('manifest').read())\nprint(data['package'])",
    )?;
    assert_eq!(
        tree["stmts"][1],
        json!({
            "op":"assign","var":"data","expr":{"e":"call_pure","args":[
                {"e":"open","mode":"r","path":{"e":"lit_str","v":"manifest"}}
            ]}
        })
    );
    assert_eq!(
        tree["stmts"][2]["expr"]["val"]["args"][0],
        json!({"e":"var","name":"data"})
    );
    Ok(())
}

#[test]
fn python_search_queries_retain_text_dependencies() -> Result<()> {
    let f = Fixture::new()?;
    let code = r#"import re; print(re.findall(r"^fn (\w+)", open("src","r").read(), re.M))"#;
    let ast = f.ast("py", code)?;
    assert_eq!(
        ast,
        f.ast("sh", &format!("python3 -c '{code}'"))?["embedded_py"]
    );
    assert_eq!(
        ast["stmts"][0],
        json!({"op":"import","module":"re","names":[]})
    );
    assert_eq!(
        ast["stmts"][1]["expr"]["val"],
        json!({"e":"call_pure","args":[
            {"e":"lit_str","v":r"^fn (\w+)"},
            {"e":"open","mode":"r","path":{"e":"lit_str","v":"src"}},
            {"e":"lit_other"}
        ]})
    );
    for (source, input) in [
        ("'sample'", json!({"e":"lit_str","v":"sample"})),
        ("body", json!({"e":"var","name":"body"})),
        (
            "Path('data').read_text()",
            json!({"e":"path_read","path":{"e":"lit_str","v":"data"}}),
        ),
        (
            "os.getenv('LABELS')",
            json!({"e":"env_read","key":{"e":"lit_str","v":"LABELS"}}),
        ),
    ] {
        let query = format!(
            "import re; import os; from pathlib import Path; print(re.findall('a', {source}))"
        );
        let tree = f.ast("py", &query)?;
        assert_eq!(
            tree["stmts"][3]["expr"]["val"]["args"],
            json!([{"e":"lit_str","v":"a"},input])
        );
    }
    Ok(())
}

#[test]
fn python_report_limits_reject_the_whole_script() -> Result<()> {
    let f = Fixture::new()?;
    for code in [
        "import tomllib as config",
        "from re import findall",
        "tomllib = data",
        "re = data",
        "sorted = data",
        "tomllib.load(stream)",
        "tomllib.load(open('file'))",
        "tomllib.load(open('file', 'wb'))",
        "tomllib.load(open('file', 'rb'), parse_float=convert)",
        "tomllib.loads(open('file'))",
        "tomllib.loads(open('file', 'rb').read())",
        "tomllib.loads(open('file', 'w').read())",
        "tomllib.loads(Path('file').read_bytes())",
        "sorted(data, key=str)",
        "sorted(data, other)",
        "re.findall(pattern, body)",
        "re.findall('a', unknown())",
        "re.findall('a', body, flags=re.M)",
        "re.findall('a', body, flags)",
        "re.findall('a', body, other.M)",
        "re.findall('a', body, re.I)",
        "re.findall('a', body, re.M, re.M)",
        "print(re.M)",
    ] {
        let tree = f.ast("py", &format!("import re; import tomllib\n{code}"))?;
        let stmts = &tree["stmts"];
        assert_eq!(stmts[0]["op"], "opaque", "{code}");
        assert_eq!(stmts[0]["line"], 2);
        assert!(stmts.get(1).is_none());
    }
    Ok(())
}

#[test]
fn python_library_reports_stop_before_native_output() -> Result<()> {
    let f = Fixture::new()?;
    f.peer(&report("PROVED").to_string(), 0)?;
    for code in [
        r#"import tomllib; print(tomllib.load(open("file","rb")))"#,
        r#"import re; print(re.findall("a","data",re.MULTILINE))"#,
    ] {
        let shell = format!("python3 -c '{code}' > out/log");
        assert_eq!(f.ast("sh", &shell)?["op"], "simple");
        for (kind, source) in [("py", code), ("sh", shell.as_str())] {
            let output = f
                .cli()
                .args(["run", "--lang", kind, "-c", source])
                .output()?;
            assert_eq!(output.status.code(), Some(1));
            assert_eq!(
                String::from_utf8(output.stderr)?.trim(),
                "Error: unsupported native Python statement"
            );
            assert!(output.stdout.is_empty());
            assert!(!f.0.path().join("out/log").exists());
        }
    }
    Ok(())
}

#[test]
fn python_text_reports_retain_receiver_effects() -> Result<()> {
    let f = Fixture::new()?;
    let ast = f.ast(
        "py",
        "from pathlib import Path\nprint(Path('data').read_text().splitlines()[0])",
    )?;
    let read = json!({"e":"path_read", "path":{"e":"lit_str", "v":"data"}});
    assert_eq!(
        ast["stmts"][1]["expr"],
        json!({"e":"stdout","val":{"e":"call_pure","args":[
            {"e":"call_pure","args":[read]}, {"e":"lit_other"}
        ]}})
    );
    let ast = f.ast("py", "body = open('data').read()\nprint(len(body.split()))")?;
    assert_eq!(
        ast["stmts"][0]["expr"],
        json!({
            "e":"open","mode":"r","path":{"e":"lit_str","v":"data"}
        })
    );
    assert_eq!(
        ast["stmts"][1]["expr"]["val"],
        json!({"e":"call_pure","args":[
            {"e":"call_pure","args":[{"e":"var","name":"body"}]}
        ]})
    );
    let ast = f.ast("py", "import os\nprint(os.getenv('LABELS').split(','))")?;
    assert_eq!(
        ast["stmts"][1]["expr"]["val"]["args"],
        json!([
            {"e":"env_read","key":{"e":"lit_str","v":"LABELS"}},
            {"e":"lit_str","v":","}
        ])
    );
    Ok(())
}

#[test]
fn python_json_reports_match_embedded_queries() -> Result<()> {
    let f = Fixture::new()?;
    let code = r#"import json; print(json.load(open("data", "rb"))["items"][0]["name"])"#;
    let ast = f.ast("py", code)?;
    assert_eq!(
        f.ast("sh", &format!("python3 -c '{code}'"))?["embedded_py"],
        ast
    );
    let input = json!({"e":"open","path":{"e":"lit_str","v":"data"},"mode":"rb"});
    let mut expected = json!({"e":"call_pure","args":[input]});
    for key in [
        json!({"e":"lit_str","v":"items"}),
        json!({"e":"lit_other"}),
        json!({"e":"lit_str","v":"name"}),
    ] {
        expected = json!({"e":"call_pure","args":[expected,key]});
    }
    assert_eq!(
        ast["stmts"][1]["expr"],
        json!({"e":"stdout","val":expected})
    );
    Ok(())
}

#[test]
fn json_projections_keep_input_dependencies() -> Result<()> {
    let f = Fixture::new()?;
    let file = json!({"e":"open","mode":"r","path":{"e":"lit_str","v":"data"}});
    let pure = |input: Value| json!({"e":"call_pure","args":[input]});
    let rows = json!({"e":"var","name":"rows"});
    let targets = json!({"e":"call_pure","args":[rows,{"e":"lit_str","v":"targets"}]});
    for (expr, expected) in [
        (r#"[t["name"] for t in rows["targets"]]"#, pure(targets)),
        (
            r#"[json.loads(line) for line in open("data")]"#,
            pure(file.clone()),
        ),
        ("rows.keys()", pure(rows.clone())),
        (
            r#"json.load(open("data")).keys()"#,
            pure(pure(file.clone())),
        ),
        (
            "json.dumps(rows, indent=2)",
            json!({"e":"call_pure","args":[rows,{"e":"lit_other"}]}),
        ),
    ] {
        let code = format!(r#"import json; rows = json.load(open("data")); print({expr})"#);
        let ast = f.ast("py", &code)?;
        assert_eq!(
            ast["stmts"][1],
            json!({"op":"assign","var":"rows","expr":pure(file.clone())})
        );
        assert_eq!(
            ast["stmts"][2]["expr"],
            json!({"e":"stdout","val":expected}),
            "{expr}"
        );
        assert_eq!(
            f.ast("sh", &format!("python3 -c '{code}'"))?["embedded_py"],
            ast
        );
    }
    Ok(())
}

#[test]
fn json_projections_reject_unaccounted_dependencies() -> Result<()> {
    let f = Fixture::new()?;
    for expr in [
        "[other['name'] for t in rows]",
        "[t[key] for t in rows]",
        "[t['name'] for t in rows if enabled]",
        "[t['name'] for t in rows for u in more]",
        "[t['name'] async for t in rows]",
        "[t['name'] for t, u in rows]",
        "[t['name'] for t in unknown()]",
        "[json.loads(other) for line in rows]",
        "[json.loads(json) for json in rows]",
        "[json.loads(line, strict=False) for line in rows]",
        "[json.loads(line) for line in open('data', 'w')]",
        "[parser.loads(line) for line in rows]",
        "[print(line) for line in rows]",
        "rows.keys('name')",
        "unknown().keys()",
        "json.dumps(rows, indent=level)",
        "json.dumps(rows, indent=True)",
        "json.dumps(rows, indent=2, sort_keys=True)",
        "json.dumps(rows, more, indent=2)",
        "json.dumps(rows, **options)",
        "other.dumps(rows, indent=2)",
    ] {
        let ast = f.ast("py", &format!("import json\nprint({expr})"))?;
        let stmts = &ast["stmts"];
        assert_eq!(stmts[0]["op"], "opaque", "{expr}");
        assert_eq!(stmts[0]["line"], 2);
        assert!(stmts.get(1).is_none());
    }
    Ok(())
}

#[test]
fn json_projections_stop_before_output_creation() -> Result<()> {
    let f = Fixture::new()?;
    f.peer(&report("PROVED").to_string(), 0)?;
    let code =
        r#"python3 -c 'import json; print([json.loads(x) for x in open("data")])' > out/log"#;
    assert_eq!(f.ast("sh", code)?["op"], "simple");
    let out = f.cli().args(["run", "-c", code]).output()?;
    assert_eq!(out.status.code(), Some(1));
    assert_eq!(
        String::from_utf8(out.stderr)?.trim(),
        "Error: unsupported native Python statement"
    );
    assert!(out.stdout.is_empty());
    assert!(!f.0.path().join("out/log").exists());
    Ok(())
}

#[test]
fn unsupported_python_reports_reject_the_whole_program() -> Result<()> {
    let f = Fixture::new()?;
    for expr in [
        "body.split(sep)",
        "body.split('')",
        "body.split(',', 1)",
        "body.splitlines(True)",
        "body.splitlines(keepends=True)",
        "unknown().split()",
        "items[key]",
        "items[True]",
        "items[-1]",
        "items[:2]",
        "items[0, 1]",
        "unknown()[0]",
        "json.load(stream)",
        "json.load(open('data', 'w'))",
        "json.load(open('data', 'a'))",
        "json.load(open('data', mode='r'))",
        "json.load(open('data').read())",
        "json.load(open('data'), hook)",
    ] {
        let tree = f.ast("py", &format!("import json\nprint({expr})"))?;
        let stmts = &tree["stmts"];
        assert_eq!(stmts[0]["op"], "opaque", "{expr}");
        assert_eq!(stmts[0]["line"], 2);
        assert!(stmts.get(1).is_none());
    }
    assert_eq!(
        f.ast("sh", "python3 -c 'print(items[key])'")?["op"],
        "opaque"
    );
    Ok(())
}

#[test]
fn python_reports_have_no_native_lowering() -> Result<()> {
    let f = Fixture::new()?;
    f.peer(&report("PROVED").to_string(), 0)?;
    for (kind, code) in [
        ("py", "print('first second'.split()[0])"),
        ("py", "print(sum(1 for x in open('data')))"),
        (
            "sh",
            r#"python3 -c 'print(all(x.strip() for x in open("data")))' > out/log"#,
        ),
        (
            "sh",
            r#"python3 -c 'print("first".splitlines())' > out/log"#,
        ),
    ] {
        let out = f.cli().args(["run", "--lang", kind, "-c", code]).output()?;
        assert_eq!(out.status.code(), Some(1));
        assert_eq!(
            String::from_utf8(out.stderr)?.trim(),
            "Error: expected a literal print argument"
        );
        assert!(out.stdout.is_empty());
        assert!(!f.0.path().join("out/log").exists());
    }
    Ok(())
}

#[test]
fn python_line_counts_preserve_the_iterable_and_its_binding() -> Result<()> {
    let f = Fixture::new()?;
    let code =
        r#"lines = open("data").read().splitlines(); print(sum(bool(x.strip()) for x in lines))"#;
    let ast = f.ast("py", code)?;
    assert_eq!(
        ast,
        f.ast("sh", &format!("python3 -c '{code}'"))?["embedded_py"]
    );
    let file = json!({"e":"open","path":{"e":"lit_str","v":"data"},"mode":"r"});
    assert_eq!(
        ast["stmts"],
        json!([
            {"op":"assign","var":"lines","expr":{"e":"call_pure","args":[file]}},
            {"op":"expr","expr":{"e":"stdout","val":{
                "e":"call_pure","args":[{"e":"var","name":"lines"}]
            }}}
        ])
    );
    for expr in [
        "sum(1 for row in open('data'))",
        "sum(1 for row in open('data', 'r') if '*' in row)",
        "sum(1 for row in open('data') if row.strip())",
        "sum(bool('ok' in row) for row in open('data'))",
        "all(row.strip() for row in open('data'))",
        "any('ok' in row for row in open('data'))",
    ] {
        let tree = f.ast("py", expr)?;
        assert_eq!(
            tree["stmts"][0]["expr"],
            json!({"e":"call_pure","args":[file]}),
            "{expr}"
        );
    }
    let env = f.ast(
        "py",
        "import os\nprint(any(x.strip() for x in os.getenv('LABELS').splitlines()))",
    )?;
    assert_eq!(
        env["stmts"][1]["expr"]["val"],
        json!({"e":"call_pure","args":[{"e":"call_pure","args":[
            {"e":"env_read","key":{"e":"lit_str","v":"LABELS"}}
        ]}]})
    );
    Ok(())
}

#[test]
fn python_line_counts_reject_unrepresented_dependencies() -> Result<()> {
    let f = Fixture::new()?;
    for expr in [
        "sum(1 for x in lines if key in x)",
        "sum(1 for x in lines if 'ok' in x in lines)",
        "sum(1 for x in lines if x.strip() if x.strip())",
        "sum(1 for x in lines if print(x))",
        "sum(1 for x in lines for y in other)",
        "sum(1 async for x in lines)",
        "sum(1 for x, y in lines)",
        "sum(2 for x in lines)",
        "sum((1 for x in lines), 1)",
        "sum(bool(x.strip()) for x in lines if x.strip())",
        "sum(bool(x.strip(), y) for x in lines)",
        "sum(bool(y.strip()) for x in lines)",
        "sum(bool(bool.strip()) for bool in lines)",
        "any(x.strip(y) for x in lines)",
        "all(x.strip(chars=y) for x in lines)",
        "all(x.strip() for x in unknown())",
        "all(x.strip() for x in data.splitlines(True))",
        "any(x.strip() for x in open('data', 'a'))",
        "any(x.strip() for x in open('data').read())",
        "any(x.strip() for x in open('data', 'rb'))",
        "any(x.strip() for x in open(path, mode='r'))",
    ] {
        let ast = f.ast("py", &format!("lines = 'a'.splitlines()\nprint({expr})"))?;
        let stmts = &ast["stmts"];
        assert_eq!(stmts[0]["op"], "opaque", "{expr}");
        assert_eq!(stmts[0]["line"], 2, "{expr}");
        assert!(stmts.get(1).is_none());
    }
    for name in ["sum", "all", "any", "bool"] {
        let ast = f.ast("py", &format!("{name} = len"))?;
        assert_eq!(ast["stmts"][0]["op"], "opaque", "{name}");
    }
    assert_eq!(
        f.ast(
            "sh",
            "python3 -c 'print(sum(1 for x in lines if y.strip()))'"
        )?["op"],
        "opaque"
    );
    Ok(())
}
