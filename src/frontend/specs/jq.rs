// `jq` reads only its file operands. Accepted forms use valueless flags
// only, then one filter and one or more literal files. Options that take
// a value name files or code (`--arg`, `--argjson`, `--slurpfile`,
// `--rawfile`, `--from-file`, `-f`, `-L`), so they stay opaque, as does a
// missing filter, a stdin operand, or an unknown flag. The checker reads
// the same operands, so a secret input reached through `jq` is refused
// by a policy that denies it.

const FLAGS: &[char] = &['c', 'e', 'r', 's', 'S', 'j', 'a', 'u'];

pub(super) fn report(args: &[&str]) -> bool {
    let mut rest = args;
    let mut operands: Vec<&str> = Vec::new();
    let mut separator = false;
    while let Some((arg, tail)) = rest.split_first() {
        if !separator && *arg == "--" {
            separator = true;
            rest = tail;
            continue;
        }
        if !separator && arg.starts_with('-') && *arg != "-" {
            let Some(chars) = arg.strip_prefix('-') else {
                return false;
            };
            if chars.is_empty() || !chars.chars().all(|c| FLAGS.contains(&c)) {
                return false;
            }
            rest = tail;
            continue;
        }
        operands.push(*arg);
        rest = tail;
    }
    operands.len() >= 2
        && !operands[0].is_empty()
        && !operands.contains(&"-")
}
