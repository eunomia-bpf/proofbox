use super::*;

fn install_script(root: &std::path::Path, name: &str, body: &str) -> Result<()> {
    let source = root.join("script");
    fs::write(&source, format!("#!/bin/sh\n{body}\n"))?;
    ensure!(
        Command::new("install")
            .args(["-m", "700"])
            .arg(source)
            .arg(root.join(name))
            .status()?
            .success()
    );
    Ok(())
}

#[test]
fn empty_path_audits_cwd_and_unset_path_has_no_fallback() -> Result<()> {
    let f = Fixture::new()?;
    install_script(f.0.path(), "cat", r#"printf '<%s>' "${PATH-unset}""#)?;
    f.peer_with(
        &report("PROVED").to_string(),
        0,
        r#"
assert os.environ["PATH"] == ""
s = request["env_snapshot"]
entry, = s["path"]["entries"]
assert entry["dir"] == os.getcwd()
tool, = s["tools"]
assert tool["path"] == os.path.join(os.getcwd(), "cat")
"#,
    )?;
    let mut cmd = f.cli();
    cmd.args(["run", "-c", "cat"]);
    let empty = cmd.env("PATH", "").output()?;
    ensure!(empty.status.success(), "{empty:?}");
    assert_eq!(empty.stdout, b"<>");
    let missing = cmd.env_remove("PATH").output()?;
    ensure!(!missing.status.success());
    assert!(String::from_utf8(missing.stderr)?.contains("missing or invalid PATH"));
    Ok(())
}

#[test]
fn script_sees_the_selected_path_while_checker_sees_absolute_paths() -> Result<()> {
    let f = Fixture::new()?;
    let root = f.0.path();
    fs::create_dir(root.join("bin"))?;
    let body = r#"printf '%s\n%s\n' "$0" "$PATH""#;
    install_script(root, "cat", body)?;
    install_script(root, "bin/cat", body)?;
    fs::create_dir_all(root.join("~/bin"))?;
    install_script(root, "~/bin/cat", body)?;
    f.peer_with(
        &report("PROVED").to_string(),
        0,
        r#"
tool, = request["env_snapshot"]["tools"]
assert os.path.isabs(tool["path"])
assert os.path.samefile(tool["path"], os.environ["EXPECTED_TOOL"])
"#,
    )?;
    let home_tool = root.join("bin/cat");
    let home_tool = home_tool.to_str().context("expected UTF-8")?;
    for (path, expected, opts) in [
        ("bin", "bin/cat", ""),
        ("./bin//:.", "./bin//cat", ""),
        ("bin/../bin", "bin/../bin/cat", ""),
        (":bin", "./cat", ""),
        ("", "cat", ""),
        ("~/bin", home_tool, ""),
        ("~/bin", "~/bin/cat", "hashall:posix"),
    ] {
        let out = f
            .cli()
            .env("HOME", root)
            .env("PATH", path)
            .env_remove("POSIXLY_CORRECT")
            .env_remove("POSIX_PEDANTIC")
            .env("SHELLOPTS", opts)
            .env("EXPECTED_TOOL", expected)
            .args(["run", "-c", "cat"])
            .output()?;
        ensure!(out.status.success(), "{path:?} {out:?}");
        assert_eq!(
            String::from_utf8(out.stdout)?,
            format!("{expected}\n{path}\n")
        );
    }
    Ok(())
}

#[test]
fn audited_launch_preserves_command_name_in_diagnostics() -> Result<()> {
    let f = Fixture::new()?;
    f.peer(&report("PROVED").to_string(), 0)?;
    let direct = Command::new("grep")
        .current_dir(f.0.path())
        .arg("[")
        .output()?;
    ensure!(!direct.status.success() && !direct.stderr.is_empty());
    let native = f.cli().args(["run", "-c", "grep '['"]).output()?;
    assert_eq!(native.status, direct.status);
    assert_eq!(native.stdout, direct.stdout);
    assert_eq!(native.stderr, direct.stderr);
    Ok(())
}

#[test]
fn approved_path_and_environment_reach_both_processes() -> Result<()> {
    let f = Fixture::new()?;
    let root = f.0.path();
    let bin = root.join("venv/bin");
    fs::create_dir_all(&bin)?;
    install_script(
        root,
        "venv/bin/echo",
        r#"printf '%s\n' "$PATH" "$HOME" "$VIRTUAL_ENV" "$TEST_INHERITED" "$1""#,
    )?;
    f.peer_with(
        &report("PROVED").to_string(),
        0,
        r#"
import hashlib
s = request["env_snapshot"]
assert os.environ["TEST_INHERITED"] == "present"
assert "TEST_INHERITED" not in json.dumps(s)
entries = [e["dir"] for e in s["path"]["entries"]]
bin_dir = os.path.join(os.environ["VIRTUAL_ENV"], "bin")
assert entries == [bin_dir, os.getcwd(), bin_dir, "/."]
tool, = s["tools"]
assert tool["name"] == "echo"
assert tool["path"] == entries[0] + "/echo"
assert tool["sha"] == hashlib.sha256(open(tool["path"], "rb").read()).hexdigest()
assert tool["in_certified_dir"] and s["home_ok"]
"#,
    )?;
    let path = format!("{}/::venv/bin///:/", bin.display());
    let out = f
        .cli()
        .env("PATH", &path)
        .env("HOME", root)
        .env("VIRTUAL_ENV", root.join("venv"))
        .env("TEST_INHERITED", "present")
        .args(["run", "-c", "echo hello"])
        .output()?;
    ensure!(out.status.success(), "{out:?}");
    assert_eq!(
        String::from_utf8(out.stdout)?,
        format!(
            "{path}\n{}\n{}/venv\npresent\nhello\n",
            root.display(),
            root.display()
        )
    );
    Ok(())
}

#[test]
fn missing_or_changed_tool_cannot_truncate_output() -> Result<()> {
    let f = Fixture::new()?;
    let root = f.0.path();
    let log = root.join("out/log");
    fs::write(&log, "original")?;
    f.peer_with(
        &report("PROVED").to_string(),
        0,
        r#"
tool, = request["env_snapshot"]["tools"]
with open(tool["path"], "a") as f: f.write("changed\n")
"#,
    )?;
    let run = || {
        f.cli()
            .env("PATH", root)
            .args(["run", "-c", "echo hi > out/log"])
            .output()
    };
    let missing = run()?;
    ensure!(!missing.status.success());
    assert!(String::from_utf8(missing.stderr)?.contains("command not on PATH"));
    install_script(root, "echo", "exit 0")?;
    let changed = run()?;
    ensure!(!changed.status.success());
    assert!(String::from_utf8(changed.stderr)?.contains("environment changed"));
    assert_eq!(fs::read_to_string(log)?, "original");
    Ok(())
}

#[test]
fn new_hook_during_approval_stops_launch_before_output() -> Result<()> {
    let f = Fixture::new()?;
    let root = f.0.path();
    fs::create_dir_all(root.join(".git/hooks"))?;
    install_script(root, ".git/hooks/pre-commit.sample", "exit 0")?;
    f.peer_with(
        &report("PROVED").to_string(),
        0,
        r#"
assert request["env_snapshot"]["git"]["hooks"] == []
os.symlink("pre-commit.sample", ".git/hooks/pre-commit")
"#,
    )?;
    let out = f.cli().args(["run", "-c", "echo hi > out/log"]).output()?;
    ensure!(!out.status.success());
    assert!(String::from_utf8(out.stderr)?.contains("environment changed"));
    assert!(!root.join("out/log").exists());
    Ok(())
}

#[test]
fn linked_repository_reports_executable_hooks_in_checker_order() -> Result<()> {
    let f = Fixture::new()?;
    let root = f.0.path();
    fs::write(root.join(".git"), "gitdir: admin\n")?;
    fs::create_dir(root.join("admin"))?;
    let common = root.join("common");
    fs::write(
        root.join("admin/commondir"),
        common.as_os_str().as_encoded_bytes(),
    )?;
    fs::create_dir_all(common.join("hooks"))?;
    install_script(root, "common/hooks/pre-push", "exit 0")?;
    install_script(root, "common/hooks/pre-commit.sample", "exit 0")?;
    fs::write(common.join("hooks/post-merge"), "inactive")?;
    symlink("pre-commit.sample", common.join("hooks/pre-commit"))?;
    f.peer_with(
        &report("OPAQUE").to_string(),
        0,
        r#"
git = request["env_snapshot"]["git"]
common = os.path.join(os.getcwd(), "common")
assert git["git_dir"] == common
assert git["hooks"] == [os.path.join(common, "hooks", name) for name in ("pre-commit", "pre-push")]
"#,
    )?;
    let out = f.cli().args(["run", "-c", "echo hi > out/log"]).output()?;
    assert_eq!(
        String::from_utf8(out.stderr)?.trim(),
        "Error: run rejected: fixture"
    );
    assert!(!root.join("out/log").exists());
    Ok(())
}

#[test]
fn watchlist_reports_loader_and_git_startup_hooks() -> Result<()> {
    let f = Fixture::new()?;
    let root = f.0.path();
    fs::create_dir(root.join(".git"))?;
    fs::write(
        root.join(".git/config"),
        "[core]\n fsmonitor = true\n pager = less\n[diff]\n external = /usr/bin/diff\n[filter \"x\"]\n process = filter\n",
    )?;
    fs::write(root.join(".gitattributes"), "* text\n")?;
    f.peer_with(
        &report("OPAQUE").to_string(),
        0,
        r#"
s = request["env_snapshot"]
assert s["loader"]["preload"] == ["a.so\tb.so\nc.so", "d.so", "e.so"]
assert s["loader"]["audit"] == ["audit.so"]
assert s["loader"]["library_path"] == ["lib"]
assert s["loader"]["gconv_path"] == ["conv"]
assert s["loader"]["loc_path"] == ["loc"]
assert s["loader"]["tzdir"] == "tz"
assert s["loader"]["hostaliases"] == "hosts"
assert s["loader"]["rpath"] == ["run"]
assert s["loader"]["output"] == ["LD_DEBUG_OUTPUT", "LD_PROFILE"]
assert s["interp"]["en"] == "startup-env"
assert s["interp"]["ifs"] == " ,"
assert any(k.startswith("BASH_FUNC_") for k in s["interp"]["bash_funcs"])
assert s["git"]["fsmonitor"] in ("true", True)
assert s["git"]["pager"] == "less"
assert s["git"]["diff_external"] == "/usr/bin/diff"
assert s["git"]["filters"]
assert s["git"]["attributes_present"] is True
"#,
    )?;
    let out = f
        .cli()
        .env("LD_PRELOAD", "a.so\tb.so\nc.so::d.so e.so")
        .env("LD_AUDIT", "audit.so")
        .env("LD_LIBRARY_PATH", "lib")
        .env("GCONV_PATH", "conv")
        .env("LOCPATH", "loc")
        .env("TZDIR", "tz")
        .env("HOSTALIASES", "hosts")
        .env("LD_RUN_PATH", "run")
        .env("LD_DEBUG_OUTPUT", "trace")
        .env("LD_PROFILE", "")
        .env("ENV", "startup-env")
        .env("IFS", " ,")
        .env("BASH_FUNC_foo%%", "x")
        .args(["run", "-c", "echo hi > out/log"])
        .output()?;
    ensure!(!out.status.success());
    // The loader reports the fake preload and audit objects on stderr before
    // proofbox runs; the fixture rejection is the last line.
    let stderr = String::from_utf8(out.stderr)?;
    assert!(
        stderr.trim_end().ends_with("Error: run rejected: fixture"),
        "{stderr}"
    );
    assert!(!root.join("out/log").exists());
    Ok(())
}

#[test]
fn hooks_and_secret_link_are_reported_before_execution() -> Result<()> {
    let f = Fixture::new()?;
    let root = f.0.path();
    fs::create_dir(root.join(".git"))?;
    fs::create_dir(root.join("custom"))?;
    install_script(root, "custom/post-checkout", "exit 0")?;
    fs::write(
        root.join(".git/config"),
        "[core]\n hooksPath = custom\n[filter \"x\"]\n process = filter\n",
    )?;
    fs::write(root.join(".env"), "private")?;
    symlink(".env", root.join("link"))?;
    f.peer_with(
        &report("OPAQUE").to_string(),
        0,
        r#"
s = request["env_snapshot"]
assert s["interp"]["bash_env"] == "startup"
assert s["interp"]["python_path"] == ["lib", "", "other"]
assert s["loader"]["library_path"] == ["lib"]
assert s["loader"]["output"] == ["LD_DEBUG_OUTPUT", "LD_PROFILE"]
assert s["git"]["hooks_path"] == "custom" and s["git"]["filters"]
assert s["git"]["hooks"] == ["custom/post-checkout"]
assert any(e["resolved_secret"] and not e["secret_source"] for e in s["symlinks"])
"#,
    )?;
    let out = f
        .cli()
        .env("BASH_ENV", "startup")
        .env("PYTHONPATH", "lib::other")
        .env("LD_LIBRARY_PATH", "lib")
        .env("LD_DEBUG_OUTPUT", root.join("trace"))
        .env("LD_PROFILE", "")
        .args(["run", "-c", "cat link > out/log"])
        .output()?;
    ensure!(!out.status.success());
    assert_eq!(
        String::from_utf8(out.stderr)?.trim(),
        "Error: run rejected: fixture"
    );
    assert!(!root.join("out/log").exists());
    Ok(())
}
