//! `diff`, `cmp` and `comm` comparisons. Each reads exactly two named
//! operands and writes only through a redirection. Options that name a
//! file (`diff --from-file`, `--to-file`, `--label` and the long forms)
//! stay opaque, as do missing or non-numeric counts. Neither form has a
//! native lowering; the checker gates the same shapes in `toolOptionsOk`.

/// Walk an option cluster: `plain` letters take no value, `apart` letters
/// take the next word, and `joined` letters take a nonempty attached value.
/// `--` ends option parsing; every later word is an operand.
/// `numeric_apart` flags take a separate value that must be decimal.
fn options(plain: &str, apart: &str, numeric_apart: &str, joined: &str, args: &[&str]) -> bool {
    let mut i = 0;
    while i < args.len() {
        let arg = args[i];
        if arg == "--" {
            // Dash-leading operands after `--` stay opaque, as for the
            // other tools: the checker's operand scan skips them.
            return !args[i + 1..].iter().any(|a| a.starts_with('-'));
        }
        if let Some(cluster) = arg.strip_prefix('-').filter(|_| arg.len() > 1) {
            for (pos, c) in cluster.chars().enumerate() {
                if plain.contains(c) {
                    continue;
                }
                // An attached value consumes the rest of the cluster.
                if joined.contains(c) && pos + 1 < cluster.len() {
                    let tail: String = cluster.chars().skip(pos + 1).collect();
                    if !tail.bytes().all(|b| b.is_ascii_digit()) {
                        return false;
                    }
                    break;
                }
                if apart.contains(c) {
                    // A separate value must be the last letter and present.
                    if pos + 1 != cluster.len() || i + 1 >= args.len() {
                        return false;
                    }
                    if numeric_apart.contains(c) && !decimal(args[i + 1]) {
                        return false;
                    }
                    i += 1;
                    break;
                }
                return false;
            }
        }
        i += 1;
    }
    true
}

fn decimal(s: &str) -> bool {
    !s.is_empty() && s.bytes().all(|b| b.is_ascii_digit())
}

/// Number of operands, skipping the value of each separate-value flag.
/// `options` has already validated the shapes, so a flag with no next
/// word cannot occur here.
fn operands(val_flags: &[&str], args: &[&str]) -> usize {
    let mut count = 0;
    let mut i = 0;
    while i < args.len() {
        let arg = args[i];
        if arg == "--" {
            count += args.len() - i - 1;
            break;
        }
        if val_flags.contains(&arg) {
            i += 2;
        } else if !arg.starts_with('-') || arg == "-" {
            count += 1;
            i += 1;
        } else {
            i += 1;
        }
    }
    count
}

fn two_operands(cmd: &str, args: &[&str]) -> bool {
    // `-` is stdin for `cmp`; the other two need named operands.
    if cmd == "cmp" && args.contains(&"-") {
        return false;
    }
    match cmd {
        "diff" => {
            options("bcBiwqrsyuzt", "UWx", "UW", "UW", args)
                && operands(&["-U", "-W", "-x"], args) == 2
                && !args.iter().any(|a| a.len() > 2 && a.starts_with("--"))
        }
        "cmp" => {
            options("lsv", "ni", "ni", "ni", args)
                && operands(&["-n", "-i"], args) == 2
                && !args.iter().any(|a| a.len() > 2 && a.starts_with("--"))
        }
        "comm" => {
            options("123z", "", "", "", args)
                && operands(&[], args) == 2
                && !args.iter().any(|a| a.len() > 2 && a.starts_with("--"))
        }
        _ => false,
    }
}

/// Whether `cmd args` is a supported `diff`, `cmp` or `comm` comparison.
pub(super) fn report(cmd: &str, args: &[&str]) -> bool {
    matches!(cmd, "diff" | "cmp" | "comm") && two_operands(cmd, args)
}
