use anyhow::{Result, bail, ensure};
use serde::{Deserialize, Serialize};
use std::path::{Component, Path, PathBuf};

#[derive(Default, Deserialize, Serialize)]
#[serde(default, deny_unknown_fields)]
pub struct Policy {
    pub read_allow: Vec<PathBuf>,
    pub write_allow: Vec<PathBuf>,
    pub delete_allow: Vec<PathBuf>,
    pub net_allow: Vec<String>,
    pub secret_paths: Vec<PathBuf>,
    pub secret_env: Vec<String>,
    pub allow_secret_to_stdout: bool,
    pub allow_secret_to_net: bool,
}

impl Policy {
    pub fn load(file: &Path, cwd: &Path) -> Result<Self> {
        let text = std::fs::read_to_string(file)?;
        let mut policy: Self = match file.extension().and_then(|ext| ext.to_str()) {
            Some("toml") => toml::from_str(&text)?,
            Some("yaml" | "yml") => serde_yaml_ng::from_str(&text)?,
            _ => bail!("expected a YAML or TOML policy"),
        };
        for path in policy
            .read_allow
            .iter_mut()
            .chain(&mut policy.write_allow)
            .chain(&mut policy.delete_allow)
            .chain(&mut policy.secret_paths)
        {
            ensure!(
                !path.as_os_str().is_empty()
                    && !path.components().any(|p| p == Component::ParentDir),
                "empty path or parent traversal in policy"
            );
            *path = cwd.join(&*path).components().collect();
        }
        Ok(policy)
    }

    pub fn authorize(&self, cwd: &Path, name: &str, write: bool) -> Result<PathBuf> {
        let path = Path::new(name);
        ensure!(
            !name.is_empty()
                && !name.contains('\0')
                && !name.ends_with('/')
                && path
                    .components()
                    .all(|part| matches!(part, Component::Normal(_) | Component::CurDir)),
            "expected relative file inside cwd"
        );
        let full = cwd.join(path);
        let allow = if write {
            &self.write_allow
        } else {
            &self.read_allow
        };
        ensure!(
            allow.iter().any(|root| full.starts_with(root)),
            "file outside policy"
        );
        ensure!(
            !self
                .secret_paths
                .iter()
                .any(|secret| full.starts_with(secret)),
            "native file access to secret denied"
        );
        Ok(path.to_owned())
    }
}
