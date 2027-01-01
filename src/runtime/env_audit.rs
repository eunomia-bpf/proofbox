//! Capture the startup inputs consumed by the Lean environment precondition.
//! Child processes inherit the host environment. Only the watchlist goes on the wire.
use crate::frontend::policy::Policy;
use anyhow::{Context, Result, bail, ensure};
use rustix::fs::{Access, AtFlags, CWD, accessat};
use serde::Serialize;
use serde_json::{Value, json};
use sha2::{Digest, Sha256};
use std::{
    env,
    ffi::OsString,
    fs, io,
    os::unix::fs::MetadataExt,
    path::{Path, PathBuf},
};

#[derive(PartialEq, Serialize)]
struct Tool {
    name: String,
    path: PathBuf,
    // A script sees the exec filename as $0. Compare the exact bytes on recheck.
    #[serde(skip)]
    launch: OsString,
    sha: String,
    in_certified_dir: bool,
}

#[derive(PartialEq, Serialize)]
pub struct LiveEnvSnapshot {
    path: Value,
    tools: Vec<Tool>,
    loader: Value,
    interp: Value,
    git: Value,
    symlinks: Vec<Value>,
    home_ok: bool,
    no_toctou: bool,
    unique_tools: bool,
}

fn owner_ok(meta: &fs::Metadata) -> bool {
    meta.uid() == 0 || meta.uid() == rustix::process::geteuid().as_raw()
}

fn writable_by_others(meta: &fs::Metadata) -> bool {
    meta.mode() & 0o022 != 0
}

struct SearchDir {
    absolute: PathBuf,
    spelling: PathBuf,
}

fn search_dirs(cwd: &Path) -> Result<Vec<SearchDir>> {
    let path = env::var("PATH").context("missing or invalid PATH")?;
    let posix = env::var_os("POSIXLY_CORRECT").is_some()
        || env::var_os("POSIX_PEDANTIC").is_some()
        || env::var("SHELLOPTS").is_ok_and(|opts| opts.split(':').any(|opt| opt == "posix"));
    let mut dirs = Vec::new();
    for item in path.split(':') {
        let mut spelling = if !posix && (item == "~" || item.starts_with("~/")) {
            let mut home = env::var_os("HOME").context("missing HOME for PATH expansion")?;
            home.push(&item[1..]);
            PathBuf::from(home)
        } else {
            PathBuf::from(item)
        };
        // toolOk appends a slash to each absolute directory. Trim only
        // trailing separators, keeping symlink and .. traversal intact.
        let dir = cwd.join(&spelling);
        let dir = dir
            .to_str()
            .context("non-UTF-8 PATH entry")?
            .trim_end_matches('/');
        let absolute = PathBuf::from(if dir.is_empty() { "/." } else { dir });
        // Only a wholly empty PATH launches a bare name (cwd is the sole
        // candidate). Empty fields within a search list launch ./name.
        if spelling.as_os_str().is_empty() && !path.is_empty() {
            spelling.push(".");
        }
        dirs.push(SearchDir { absolute, spelling });
    }
    Ok(dirs)
}

fn resolve_tool(name: &str, dirs: &[SearchDir]) -> Result<Tool> {
    ensure!(
        !name.is_empty() && !name.contains(['/', '\0']),
        "expected a bare command name"
    );
    for dir in dirs {
        let path = dir.absolute.join(name);
        if !path.is_file() || accessat(CWD, &path, Access::EXEC_OK, AtFlags::EACCESS).is_err() {
            continue;
        }
        let mut file = fs::File::open(&path)?;
        let meta = file.metadata()?;
        ensure!(meta.is_file(), "expected regular executable");
        let mut digest = Sha256::new();
        io::copy(&mut file, &mut digest)?;
        let parent = dir.absolute.metadata()?;
        return Ok(Tool {
            name: name.to_owned(),
            path,
            launch: dir.spelling.join(name).into_os_string(),
            sha: format!("{:x}", digest.finalize()),
            in_certified_dir: owner_ok(&parent)
                && !writable_by_others(&parent)
                && owner_ok(&meta)
                && !writable_by_others(&meta),
        });
    }
    bail!("command not on PATH: {name}")
}

impl LiveEnvSnapshot {
    pub fn collect<'a>(
        cwd: &Path,
        policy: &Policy,
        names: impl Iterator<Item = &'a str>,
        files: impl Iterator<Item = &'a str>,
    ) -> Result<Self> {
        ensure!(cwd.to_str().is_some(), "non-UTF-8 working directory");
        let dirs = search_dirs(cwd)?;
        let mut entries = Vec::new();
        for dir in dirs.iter().map(|entry| &entry.absolute) {
            let meta = dir.metadata().ok().filter(fs::Metadata::is_dir);
            // Keep unavailable entries in order and uncertified. Never turn
            // a missing or inaccessible directory into a trusted search path.
            entries.push(json!({
                "dir": dir, "owner_ok": meta.as_ref().is_some_and(owner_ok),
                "writable_by_others": meta.as_ref().is_some_and(writable_by_others),
            }));
        }

        let mut tools: Vec<Tool> = Vec::new();
        for name in names {
            if !tools.iter().any(|tool| tool.name == name) {
                tools.push(resolve_tool(name, &dirs)?);
            }
        }
        let python = tools
            .iter()
            .find(|t| t.name == "python3")
            .map(|t| t.path.as_path());
        let interp = interpreter(python)?;
        let watched = dirs
            .into_iter()
            .map(|dir| dir.absolute)
            .chain(tools.iter().map(|tool| tool.path.clone()))
            .chain(files.map(|name| cwd.join(name)));
        let symlinks = symlink_edges(policy, watched)?;
        Ok(Self {
            path: json!({"entries": entries}),
            tools,
            loader: loader()?,
            interp,
            git: git_snapshot(cwd)?,
            symlinks,
            home_ok: env::var_os("HOME").is_none_or(|home| Path::new(&home).is_dir()),
            // Stability through exec is a host assumption. The second snapshot
            // detects changes across the checker call, not subsequent races.
            no_toctou: true,
            unique_tools: true,
        })
    }

    pub fn launch_path(&self, cwd: &Path, name: &str) -> Result<&Path> {
        let tool = self
            .tools
            .iter()
            .find(|t| t.name == name)
            .context("tool absent from audited plan")?;
        let launch = Path::new(&tool.launch);
        ensure!(
            cwd.join(launch) == tool.path,
            "launch path differs from audited path"
        );
        Ok(launch)
    }

    pub fn check_output(&self, output: &Path) -> Result<()> {
        if output.try_exists()? {
            let meta = output.metadata()?;
            for tool in &self.tools {
                let executable = tool.path.metadata()?;
                ensure!(
                    (meta.dev(), meta.ino()) != (executable.dev(), executable.ino()),
                    "output aliases executable"
                );
            }
        }
        Ok(())
    }
}

fn variable(key: &str) -> Result<Option<String>> {
    env::var_os(key)
        .map(|value| {
            value
                .into_string()
                .map_err(|_| anyhow::anyhow!("non-UTF-8 {key}"))
        })
        .transpose()
}

fn list(key: &str) -> Result<Vec<String>> {
    let value = variable(key)?.unwrap_or_default();
    if value.is_empty() {
        return Ok(Vec::new());
    }
    Ok(value.split(':').map(str::to_owned).collect())
}

fn optional_text(path: &Path) -> Result<Option<String>> {
    match path.symlink_metadata() {
        Err(err) if err.kind() == io::ErrorKind::NotFound => Ok(None),
        Err(err) => Err(err.into()),
        Ok(meta) => {
            ensure!(
                meta.is_file(),
                "expected regular configuration file {}",
                path.display()
            );
            Ok(Some(fs::read_to_string(path)?))
        }
    }
}

fn loader() -> Result<Value> {
    let inherited = variable("LD_PRELOAD")?.unwrap_or_default();
    let preload = optional_text(Path::new("/etc/ld.so.preload"))?.unwrap_or_default();
    let system: Vec<_> = preload
        .lines()
        .map(|line| line.split('#').next().unwrap_or_default())
        .flat_map(str::split_whitespace)
        .collect();
    // The loader itself acts on these before main. Even an empty value is a
    // setting, and LD_PROFILE alone writes to a default directory.
    let output: Vec<_> = [
        "LD_DEBUG",
        "LD_DEBUG_OUTPUT",
        "LD_PROFILE",
        "LD_PROFILE_OUTPUT",
    ]
    .into_iter()
    .filter(|key| env::var_os(key).is_some())
    .collect();
    Ok(json!({
        // Keep in step with `preloadEntries` in Verish/OS/Eval.lean: entries
        // are separated by colons or ASCII whitespace, empty fields dropped.
        "preload": inherited
            .split(|c: char| c == ':' || c.is_ascii_whitespace())
            .filter(|s| !s.is_empty())
            .collect::<Vec<_>>(),
        "audit": list("LD_AUDIT")?,
        "library_path": list("LD_LIBRARY_PATH")?, "etc_preload": system,
        "gconv_path": list("GCONV_PATH")?, "loc_path": list("LOCPATH")?,
        "tzdir": variable("TZDIR")?.unwrap_or_default(),
        "hostaliases": variable("HOSTALIASES")?.unwrap_or_default(),
        "rpath": list("LD_RUN_PATH")?, "output": output,
    }))
}

fn interpreter(python: Option<&Path>) -> Result<Value> {
    let mut functions = Vec::new();
    for (key, _) in env::vars_os() {
        if key.as_encoded_bytes().starts_with(b"BASH_FUNC_") {
            functions.push(
                key.into_string()
                    .map_err(|_| anyhow::anyhow!("invalid function name"))?,
            );
        }
    }
    // A trusted installation provides the original venv configuration.
    // Detect unsafe ownership or permissions on the interpreter's config.
    let mut unsafe_config = false;
    if let Some(bin) = python.and_then(Path::parent) {
        for dir in [Some(bin), bin.parent()].into_iter().flatten() {
            let config = dir.join("pyvenv.cfg");
            if config.try_exists()? {
                let meta = config.symlink_metadata()?;
                unsafe_config |= !meta.is_file() || !owner_ok(&meta) || writable_by_others(&meta);
            }
        }
    }
    // Native Python uses -I -S, without site initialization or .pth processing.
    Ok(json!({
        "bash_env": variable("BASH_ENV")?, "en": variable("ENV")?, "bash_funcs": functions,
        // Any IFS value changes word splitting from the checker's model.
        "ifs": variable("IFS")?,
        "python_path": list("PYTHONPATH")?, "python_exe": python,
        "python_writes_sys_path": false, "python_pth": [], "site_customize": null,
        "pyvenv_modified": unsafe_config,
    }))
}

// Keep the order of gitHookNames in Verish/OS/Eval.lean. The snapshot
// compares a list, and executable .sample files are not active hooks.
const GIT_HOOKS: &[&str] = &[
    "applypatch-msg",
    "pre-applypatch",
    "post-applypatch",
    "pre-commit",
    "pre-merge-commit",
    "prepare-commit-msg",
    "commit-msg",
    "post-commit",
    "pre-rebase",
    "post-checkout",
    "post-merge",
    "pre-push",
    "post-rewrite",
    "pre-auto-gc",
    "post-index-change",
    "reference-transaction",
    "sendemail-validate",
    "fsmonitor-watchman",
];

fn git_hooks(root: &Path, directory: &str) -> Result<Vec<String>> {
    use io::ErrorKind::{NotADirectory, NotFound};

    let mut hooks = Vec::new();
    for name in GIT_HOOKS {
        let hook = format!("{directory}/{name}");
        let path = root.join(&hook);
        match path.metadata() {
            Ok(meta) if meta.is_file() => {}
            Ok(_) => continue,
            Err(e) if matches!(e.kind(), NotFound | NotADirectory) => continue,
            Err(e) => return Err(e.into()),
        }
        match accessat(CWD, path, Access::EXEC_OK, AtFlags::EACCESS) {
            Ok(()) => hooks.push(hook),
            Err(rustix::io::Errno::ACCESS) => continue,
            Err(e) => return Err(e.into()),
        }
    }
    Ok(hooks)
}

/// Read repository-local settings without starting Git or evaluating includes.
fn git_snapshot(cwd: &Path) -> Result<Value> {
    let mut git = json!({"hooks": [], "filters": [], "attributes_present": false});
    for root in cwd.ancestors() {
        let marker = root.join(".git");
        let dir = if marker.is_dir() {
            marker
        } else if let Some(text) = optional_text(&marker)? {
            root.join(
                text.trim()
                    .strip_prefix("gitdir: ")
                    .context("invalid gitdir")?,
            )
        } else {
            continue;
        };
        ensure!(dir.is_dir(), "missing gitdir");
        let common = match optional_text(&dir.join("commondir"))? {
            Some(path) => dir.join(path.trim()),
            None => dir.clone(),
        };
        // Linked worktrees share the default hooks directory.
        git["git_dir"] = json!(common);
        git["attributes_present"] = json!(
            root.join(".gitattributes").try_exists()?
                || common.join("info/attributes").try_exists()?
        );
        for path in [common.join("config"), dir.join("config.worktree")] {
            let Some(text) = optional_text(&path)? else {
                continue;
            };
            let config = gix_config::File::try_from(text.as_str()).context("invalid Git config")?;
            ensure!(
                config.sections_by_name("include").is_none()
                    && config.sections_by_name("includeIf").is_none(),
                "unresolved Git config include"
            );
            for (section, key, field) in [
                ("core", "fsmonitor", "fsmonitor"),
                ("core", "pager", "pager"),
                ("core", "hooksPath", "hooks_path"),
                ("diff", "external", "diff_external"),
            ] {
                for entry in config.sections_by_name(section).into_iter().flatten() {
                    if let Some(value) = entry.value_implicit(key) {
                        git[field] = json!(value.map(|v| v.to_string()).unwrap_or_default());
                    }
                }
            }
            for filter in config.sections_by_name("filter").into_iter().flatten() {
                for key in ["clean", "smudge", "process"] {
                    if filter.value_implicit(key).is_some() {
                        git["filters"]
                            .as_array_mut()
                            .context("expected filters")?
                            .push(json!(key));
                    }
                }
            }
        }
        let default = format!("{}/hooks", common.display());
        let hooks = git["hooks_path"].as_str().unwrap_or(&default);
        git["hooks"] = json!(git_hooks(root, hooks)?);
        break;
    }
    Ok(git)
}

/// Watch just the paths referenced by the plan, including intermediate links.
/// File I/O still uses openat2 with NO_SYMLINKS.
fn symlink_edges(policy: &Policy, watched: impl Iterator<Item = PathBuf>) -> Result<Vec<Value>> {
    let secret = |path: &Path| {
        policy
            .secret_paths
            .iter()
            .any(|root| path.starts_with(root))
    };
    let mut seen = std::collections::HashSet::new();
    let mut edges = Vec::new();
    for file in watched {
        for path in file.ancestors() {
            if !seen.insert(path.to_owned()) || !path.is_symlink() {
                continue;
            }
            let target = path.canonicalize().ok();
            edges.push(json!({
                "path": path,
                "target": target.as_deref().unwrap_or(Path::new("")).to_str().context("invalid link target")?,
                "secret_source": secret(path),
                "resolved_secret": target.as_deref().is_some_and(secret),
                "resolved": target.is_some(),
            }));
        }
    }
    Ok(edges)
}
